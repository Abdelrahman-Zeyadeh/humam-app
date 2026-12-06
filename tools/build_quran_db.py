#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
يبني assets/quran/quran.db من اللقطة الخام في tools/raw/ (راجع raw/README.md
لمصدر البيانات وترخيصها). يُشغَّل يدوياً عند الحاجة لإعادة توليد قاعدة
البيانات — ليس جزءاً من عملية بناء التطبيق وقت التشغيل.

الاستخدام:
    python tools/build_quran_db.py

يفشل بخطأ واضح (exit code != 0) إن اختل عدد السور (114) أو الآيات (6236)
أو أي تحقق اتساق آخر — لا يُكتب ملف ناقص أو خاطئ أبداً.

يضيف أيضاً جدولي `page_lines` و`words` (تخطيط الصفحة وكلمات خط QCF V2)
عبر `quran_layout.merge_layout` — راجع ذلك الملف لتفاصيل الدمج والتحقق.
"""
from __future__ import annotations

import json
import re
import sqlite3
import sys
from pathlib import Path

from quran_layout import merge_layout
from quran_metadata import load_hizb_lookup, load_revelation_order_lookup, load_rub_lookup, load_sajda_lookup
from quran_mutashabihat import merge_mutashabihat
from quran_texts import merge_texts
from text_normalize import build_quran_search_field, normalize_search_text, strip_diacritics_for_display
from update_surah_names import CANONICAL_SURAHS

ROOT = Path(__file__).resolve().parent
RAW = ROOT / "raw"
OUT_DIR = ROOT.parent / "assets" / "quran"
OUT_DB = OUT_DIR / "quran.db"

RAW_PAGES_DB = RAW / "qpc-v2-15-lines.db"  # تخطيط الصفحات (QUL)
RAW_WORDS_DB = RAW / "qpc-v2.db"  # كلمات بخط QCF V2 لكل صفحة (QUL)

EXPECTED_SURAHS = 114
EXPECTED_AYAHS = 6236

# سورة التوبة الوحيدة بلا بسملة. الفاتحة بسملتها آية ١ داخل نص السورة نفسه
# (مضمّنة بتدفق الآيات) لا سطر بسملة منفصل قبلها.
SURAH_NO_BISMILLAH = 9
SURAH_FATIHA = 1

CANONICAL_SURAHS_MAP = {
    sid: (name_ar, name_plain) for sid, name_ar, name_plain in CANONICAL_SURAHS
}

def load_json(name: str):
    path = RAW / name
    if not path.exists():
        sys.exit(f"خطأ: الملف الخام غير موجود: {path}")
    with path.open(encoding="utf-8") as f:
        return json.load(f)


def main() -> None:
    info = load_json("info.json")
    uthmani = load_json("ara-quranuthmanihaf.json")

    chapters = info["chapters"]
    if len(chapters) != EXPECTED_SURAHS:
        sys.exit(f"فشل التحقق: عدد السور {len(chapters)} != {EXPECTED_SURAHS}")

    # نص كل آية: {(surah, ayah): text}
    # إزالة المسافات الخاطئة بين تنوين الفتح حصراً وحرف الألف/الياء التابع لنفس الكلمة
    # (مثال: 'عِلْمࣰ ا' -> 'عِلْمࣰا'، 'هُدࣰ ى' -> 'هُدࣰى'، 'نَارࣰ ا' -> 'نَارࣰا')
    text_by_key: dict[tuple[int, int], str] = {}
    for row in uthmani["quran"]:
        raw_text = row["text"]
        cleaned_text = re.sub(
            r'([\u064B\u08F0])\s+([اى][ۖ-ۭ]?)(?=\s|$|[\u2000-\u200F])',
            r'\1\2',
            raw_text,
        )
        text_by_key[(row["chapter"], row["verse"])] = cleaned_text

    if len(text_by_key) != EXPECTED_AYAHS:
        sys.exit(f"فشل التحقق: عدد نصوص الآيات {len(text_by_key)} != {EXPECTED_AYAHS}")

    # حزب/ربع/تصنيف سجدة/ترتيب نزول — من QUL، راجع quran_metadata.py
    hizb_lookup = load_hizb_lookup(RAW)
    rub_lookup = load_rub_lookup(RAW)
    sajda_lookup = load_sajda_lookup(RAW)
    revelation_order_lookup = load_revelation_order_lookup(RAW)
    if len(set(hizb_lookup.values())) != 60:
        sys.exit(f"فشل التحقق: {len(set(hizb_lookup.values()))} حزباً != 60")
    if len(set(rub_lookup.values())) != 240:
        sys.exit(f"فشل التحقق: {len(set(rub_lookup.values()))} ربعاً != 240")
    if len(sajda_lookup) != 15:
        sys.exit(f"فشل التحقق: {len(sajda_lookup)} سجدة != 15")

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    if OUT_DB.exists():
        OUT_DB.unlink()

    conn = sqlite3.connect(OUT_DB)
    conn.executescript(
        """
        CREATE TABLE surahs (
          id INTEGER PRIMARY KEY,
          name_ar TEXT NOT NULL,
          name_ar_plain TEXT NOT NULL,
          name_en TEXT NOT NULL,
          revelation_place TEXT NOT NULL,
          revelation_order INTEGER,
          ayah_count INTEGER NOT NULL,
          start_page INTEGER NOT NULL,
          bismillah_pre INTEGER NOT NULL
        );

        CREATE TABLE ayahs (
          id INTEGER PRIMARY KEY,
          surah INTEGER NOT NULL,
          ayah INTEGER NOT NULL,
          page INTEGER NOT NULL,
          juz INTEGER NOT NULL,
          hizb INTEGER,
          rub INTEGER,
          manzil INTEGER NOT NULL,
          sajda_type TEXT,
          text_uthmani TEXT NOT NULL,
          text_search TEXT NOT NULL
        );
        CREATE INDEX idx_ayah_page ON ayahs(page);
        CREATE UNIQUE INDEX idx_ayah_key ON ayahs(surah, ayah);

        CREATE VIRTUAL TABLE fts_ayahs USING fts5(
          text_search, content='ayahs', content_rowid='id'
        );
        """
    )

    ayah_id = 0
    ayah_id_by_key: dict[tuple[int, int], int] = {}
    for chapter in chapters:
        surah_no = chapter["chapter"]
        verses = chapter["verses"]
        if not verses:
            sys.exit(f"فشل التحقق: السورة {surah_no} بلا آيات في info.json")

        name_ar, name_ar_plain = CANONICAL_SURAHS_MAP.get(
            surah_no,
            (
                chapter["arabicname"].strip().replace("\u0653", ""),
                strip_diacritics_for_display(chapter["arabicname"].strip().replace("\u0653", "")),
            ),
        )
        revelation_place = "makkah" if chapter["revelation"] == "Mecca" else "madinah"
        bismillah_pre = 0 if surah_no in (SURAH_NO_BISMILLAH, SURAH_FATIHA) else 1

        conn.execute(
            """INSERT INTO surahs
               (id, name_ar, name_ar_plain, name_en, revelation_place,
                revelation_order, ayah_count, start_page, bismillah_pre)
               VALUES (?,?,?,?,?,?,?,?,?)""",
            (
                surah_no,
                name_ar,
                name_ar_plain,
                chapter["name"],
                revelation_place,
                revelation_order_lookup.get(surah_no),
                len(verses),
                verses[0]["page"],
                bismillah_pre,
            ),
        )

        for v in verses:
            key = (surah_no, v["verse"])
            text = text_by_key.get(key)
            if text is None:
                sys.exit(f"فشل التحقق: لا يوجد نص للآية {surah_no}:{v['verse']}")

            ayah_id += 1
            ayah_id_by_key[key] = ayah_id
            conn.execute(
                """INSERT INTO ayahs
                   (id, surah, ayah, page, juz, hizb, rub, manzil, sajda_type,
                    text_uthmani, text_search)
                   VALUES (?,?,?,?,?,?,?,?,?,?,?)""",
                (
                    ayah_id,
                    surah_no,
                    v["verse"],
                    v["page"],
                    v["juz"],
                    hizb_lookup.get(key),
                    rub_lookup.get(key),
                    v["manzil"],
                    sajda_lookup.get(key),
                    text,
                    build_quran_search_field(text),
                ),
            )

    if ayah_id != EXPECTED_AYAHS:
        sys.exit(f"فشل التحقق: أُدرجت {ayah_id} آية != {EXPECTED_AYAHS}")

    conn.execute("INSERT INTO fts_ayahs(rowid, text_search) SELECT id, text_search FROM ayahs")

    merge_layout(conn, RAW_PAGES_DB, RAW_WORDS_DB, ayah_id_by_key)
    merge_texts(conn, RAW, ayah_id_by_key)
    merge_mutashabihat(conn, RAW, ayah_id_by_key)

    # ⚠️ **PRAGMA user_version هون يطابق QuranDatabase.schemaVersion بطبقة
    # drift حرفياً — درift يستخدم نفس الـ pragma داخلياً لتتبّع إصدار
    # البنية (الأعمدة)، ويرفض فتح ملف لا يطابق قيمته دون استراتيجية
    # ترحيل**. لا تغيّر هذا الرقم إلا مع رفع `QuranDatabase.schemaVersion`
    # بنفس القيمة (تغيّر بنية جدول فعلي). تعبئة hizb/rub/sajda_type/
    # revelation_order كانت تغيير *بيانات* لا *بنية* — بقيت ٢ عمداً؛ رُفعت
    # الآن لـ٣ لأن جدول `mutashabihat` الجديد **بنية** فعلية (جدول كامل
    # إضافي)، بخلاف تلك. `quran_db_version.txt` بالأسفل آلية منفصلة
    # لإجبار إعادة نسخ الـ asset عند تغيّر المحتوى بلا علاقة ببنية الجدول.
    conn.execute("PRAGMA user_version = 3")

    # تحقق نهائي مباشرة من القاعدة المكتوبة، لا من العدادات فقط
    (surah_count,) = conn.execute("SELECT COUNT(*) FROM surahs").fetchone()
    (ayah_count,) = conn.execute("SELECT COUNT(*) FROM ayahs").fetchone()
    (ayah_sum,) = conn.execute("SELECT SUM(ayah_count) FROM surahs").fetchone()
    if surah_count != EXPECTED_SURAHS or ayah_count != EXPECTED_AYAHS or ayah_sum != EXPECTED_AYAHS:
        sys.exit(
            f"فشل التحقق النهائي: سور={surah_count} آيات={ayah_count} "
            f"مجموع ayah_count={ayah_sum}"
        )
    (null_hizb,) = conn.execute("SELECT COUNT(*) FROM ayahs WHERE hizb IS NULL").fetchone()
    (null_rub,) = conn.execute("SELECT COUNT(*) FROM ayahs WHERE rub IS NULL").fetchone()
    (null_revelation,) = conn.execute("SELECT COUNT(*) FROM surahs WHERE revelation_order IS NULL").fetchone()
    (sajda_count,) = conn.execute("SELECT COUNT(*) FROM ayahs WHERE sajda_type IS NOT NULL").fetchone()
    if null_hizb or null_rub or null_revelation:
        sys.exit(
            f"فشل التحقق النهائي: آيات بلا حزب={null_hizb} بلا ربع={null_rub} "
            f"سور بلا ترتيب نزول={null_revelation}"
        )
    if sajda_count != 15:
        sys.exit(f"فشل التحقق النهائي: {sajda_count} آية سجدة != 15")

    conn.commit()
    conn.close()

    # يُقرأ بجانب quran.db كـ asset منفصل — يقارنه QuranDatabase بنسخة
    # محفوظة بمجلد المستندات ليقرر إعادة نسخ القاعدة عند تغيّره، بدل
    # الاعتماد فقط على "الملف موجود؟" (كان سيُبقي نسخة قديمة بلا الجداول
    # الجديدة عالأجهزة التي جرّبت التطبيق قبل هذا التحديث).
    (OUT_DIR / "quran_db_version.txt").write_text("5", encoding="utf-8")

    size_kb = OUT_DB.stat().st_size / 1024
    print(f"تم بنجاح: {OUT_DB} ({size_kb:.0f} كيلوبايت)")
    print(f"  سور: {surah_count}  آيات: {ayah_count}")


if __name__ == "__main__":
    main()
