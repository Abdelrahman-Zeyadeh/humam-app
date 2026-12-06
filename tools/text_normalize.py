#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
تطبيع نص عربي للبحث (حذف تشكيل + توحيد حروف متشابهة رسماً) — مشترك بين
`build_quran_db.py` و`build_hadith_db.py`. **يجب** تطبيق نفس المنطق على
مدخل المستخدم وقت البحث (`arabic_normalizer.dart` بطرف Dart).
"""
from __future__ import annotations

import re

# نطاقات التشكيل وعلامات الضبط بما فيها علامات التنوين القرآنية U+08F0-U+08F2
_DIACRITICS = re.compile(
    "[" + "".join(
        chr(c) for c in list(range(0x0610, 0x061B)) + list(range(0x064B, 0x0660))
        + list(range(0x06D6, 0x06ED + 1)) + list(range(0x08F0, 0x08F3))
        + [0x0670]
    ) + "]"
)

_DIACRITICS_EXCEPT_DAGGER = re.compile(
    "[" + "".join(
        chr(c) for c in list(range(0x0610, 0x061B)) + list(range(0x064B, 0x0660))
        + list(range(0x06D6, 0x06ED + 1)) + list(range(0x08F0, 0x08F3))
    ) + "]"
)


def normalize_search_text(text: str) -> str:
    """تطبيع أساسي للنصوص العربية العامة (كالحديث والتطبيقات الأخرى)"""
    t = text
    # دمج الهمزات المنفصلة
    t = t.replace('\u0627\u0654', 'ا').replace('\u0627\u0655', 'ا')
    t = t.replace('\u064A\u0654', 'ئ').replace('\u0649\u0654', 'ئ').replace('\u0640\u0654', 'ئ')
    t = t.replace('\u0648\u0654', 'ؤ')
    
    t = _DIACRITICS.sub("", t)
    t = t.replace("ـ", "")  # تطويل
    t = re.sub(r"ءا", "ا", t)
    t = re.sub("[آأإٱ]", "ا", t)  # أإآٱ -> ا
    t = t.replace("ة", "ه")  # ة -> ه
    t = t.replace("ى", "ي")  # ى -> ي
    return re.sub(r"\s+", " ", t).strip()


def normalize_quran_clean(text: str) -> str:
    """تطبيع النص القرآني العثماني للرسم القياسي الإملائي الحديث المعتاد لدى المستخدم"""
    t = text
    t = t.replace('\u0627\u0654', 'ا').replace('\u0627\u0655', 'ا')
    t = t.replace('\u064A\u0654', 'ئ').replace('\u0649\u0654', 'ئ').replace('\u0640\u0654', 'ئ')
    t = t.replace('\u0648\u0654', 'ؤ')
    t = t.replace('\u06E7', 'ي')  # إبراهيم في سورة البقرة

    # حذف التشكيل عدا الألف الخنجرية
    t = _DIACRITICS_EXCEPT_DAGGER.sub('', t)
    t = t.replace('ـ', '')

    # الواو الحاملة للألف الخنجرية (الصلاة، الزكاة، الحياة، الربا...)
    t = t.replace('وٰة', 'اة')
    t = t.replace('ربوٰ', 'ربا')

    # الكلمات التي لا يُكتب فيها ألف رسماً إملائياً حديثاً
    t = re.sub(r'هٰ(ذ[اهيك])', r'ه\1', t)
    t = re.sub(r'هٰ(ؤ[للا])', r'ه\1', t)
    t = re.sub(r'ذٰ(ل[ككم])', r'ذ\1', t)
    t = re.sub(r'كذٰ(ل[ككم])', r'كذ\1', t)
    t = re.sub(r'ولٰ(ك[نن])', r'ول\1', t)
    t = re.sub(r'لٰ(ك[نن])', r'ل\1', t)
    t = re.sub(r'اولٰ(ئ[ككم])', r'اول\1', t)
    t = re.sub(r'فاولٰ(ئ[ككم])', r'فاول\1', t)
    t = re.sub(r'رحمٰن', 'رحمن', t)
    t = re.sub(r'الٰه', 'اله', t)

    # ياء / ألف مقصورة في أواخر الكلمات
    t = re.sub(r'[ىي]ٰ', 'ي', t)

    # سائر الألفات الخنجرية تُستبدل بألف عادية (مالك، الصراط، العالمين، الكتاب، السماوات...)
    t = t.replace('ٰ', 'ا')

    # همزة منفصلة متبوعة بألف (ءامنوا -> امنوا، ءايات -> ايات)
    t = re.sub(r'ءا', 'ا', t)

    # توحيد الحروف
    t = re.sub(r'[آأإٱ]', 'ا', t)
    t = t.replace('ة', 'ه')
    t = t.replace('ى', 'ي')
    return re.sub(r'\s+', ' ', t).strip()


def build_quran_search_field(text_uthmani: str) -> str:
    """يبني حقل `text_search` الغني الجامع بين الرسم القياسي الحديث والرسم العثماني القديم وبدائل البحث الشائعة"""
    clean = normalize_quran_clean(text_uthmani)
    uth_stripped = normalize_search_text(text_uthmani)

    clean_words = clean.split()
    uth_words = uth_stripped.split()

    all_set = set(clean_words)
    diff_set = set(uth_words) - all_set

    # تجريد الواو والفاء العاطفتين للسماح بالبحث عن الكلمة المجردة (مثل: والعاكفين -> العاكفين)
    unprefixed = set()
    for w in clean_words + uth_words:
        if (w.startswith('و') or w.startswith('ف')) and len(w) >= 4:
            base = w[1:]
            if base not in all_set:
                unprefixed.add(base)

    # البدائل المزدوجة المتكافئة الشائعة في البحث
    extras = set()
    for w in clean_words:
        if 'رحمن' in w:
            extras.add(w.replace('رحمن', 'رحمان'))
        if 'رحمان' in w:
            extras.add(w.replace('رحمان', 'رحمن'))
        if 'سماوات' in w:
            extras.add(w.replace('سماوات', 'سموات'))
            extras.add(w.replace('سماوات', 'سموت'))
        if 'سموات' in w:
            extras.add(w.replace('سموات', 'سماوات'))
            extras.add(w.replace('سموات', 'سموت'))
        if 'داود' in w:
            extras.add(w.replace('داود', 'داوود'))
        if 'داوود' in w:
            extras.add(w.replace('داوود', 'داود'))
        if 'ابراهيم' in w:
            extras.add(w.replace('ابراهيم', 'ابرهيم'))
        if 'اسماعيل' in w:
            extras.add(w.replace('اسماعيل', 'اسمعيل'))
        if 'اسحاق' in w:
            extras.add(w.replace('اسحاق', 'اسحق'))
        if 'سليمان' in w:
            extras.add(w.replace('سليمان', 'سليمن'))
        if 'هارون' in w:
            extras.add(w.replace('هارون', 'هرون'))
        if 'الصلاه' in w:
            extras.add(w.replace('الصلاه', 'الصلوه'))
            extras.add(w.replace('الصلاه', 'الصلوة'))
        if 'الزكاه' in w:
            extras.add(w.replace('الزكاه', 'الزكوه'))
        if 'الحياه' in w:
            extras.add(w.replace('الحياه', 'الحيوه'))
        if 'الصالحات' in w:
            extras.add(w.replace('الصالحات', 'الصلحات'))
        if 'الصراط' in w:
            extras.add(w.replace('الصراط', 'الصرط'))
            extras.add(w.replace('الصراط', 'صراط'))
            extras.add(w.replace('الصراط', 'صرط'))
        if 'العالمين' in w:
            extras.add(w.replace('العالمين', 'العلمين'))
        if 'الكتاب' in w:
            extras.add(w.replace('الكتاب', 'الكتب'))

    combined_alternates = (diff_set | unprefixed | extras) - all_set
    if combined_alternates:
        return f"{clean} {' '.join(sorted(combined_alternates))}"
    return clean


def strip_diacritics(text: str) -> str:
    return _DIACRITICS.sub("", text).replace("ـ", "")


def strip_diacritics_for_display(text: str) -> str:
    """نسخة آمنة للعرض من [strip_diacritics] — تستبدل الألف الخنجرية بحرف بدل حذفها."""
    text = text.replace("اٰ", "آ")
    text = text.replace("ٰي", "ى")
    text = text.replace("ٰ", "ا")
    return strip_diacritics(text)
