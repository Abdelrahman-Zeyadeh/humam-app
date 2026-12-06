/// مدينة يدوية لإحداثيات مواقيت الصلاة — بديل لمن لا يريد/لا يستطيع
/// منح إذن الموقع الجغرافي (بند ٢-٣ من `FIX_PLAN.md`).
class ManualCity {
  const ManualCity({
    required this.nameAr,
    required this.countryAr,
    required this.lat,
    required this.lon,
  });

  final String nameAr;
  final String countryAr;
  final double lat;
  final double lon;
}

/// قائمة مدن رئيسية موزّعة جغرافياً — بيانات إحداثيات ثابتة بلا شبكة.
const List<ManualCity> kManualCities = [
  ManualCity(
    nameAr: 'مكة المكرمة',
    countryAr: 'السعودية',
    lat: 21.4225,
    lon: 39.8262,
  ),
  ManualCity(
    nameAr: 'المدينة المنورة',
    countryAr: 'السعودية',
    lat: 24.4686,
    lon: 39.6142,
  ),
  ManualCity(
    nameAr: 'الرياض',
    countryAr: 'السعودية',
    lat: 24.7136,
    lon: 46.6753,
  ),
  ManualCity(nameAr: 'جدة', countryAr: 'السعودية', lat: 21.4858, lon: 39.1925),
  ManualCity(
    nameAr: 'الدمام',
    countryAr: 'السعودية',
    lat: 26.4207,
    lon: 50.0888,
  ),
  ManualCity(
    nameAr: 'الخبر',
    countryAr: 'السعودية',
    lat: 26.2794,
    lon: 50.2083,
  ),
  ManualCity(
    nameAr: 'الطائف',
    countryAr: 'السعودية',
    lat: 21.2854,
    lon: 40.4183,
  ),
  ManualCity(nameAr: 'أبها', countryAr: 'السعودية', lat: 18.2164, lon: 42.5053),
  ManualCity(nameAr: 'تبوك', countryAr: 'السعودية', lat: 28.3835, lon: 36.5662),
  ManualCity(
    nameAr: 'بريدة',
    countryAr: 'السعودية',
    lat: 26.3260,
    lon: 43.9750,
  ),
  ManualCity(nameAr: 'حائل', countryAr: 'السعودية', lat: 27.5114, lon: 41.7208),
  ManualCity(
    nameAr: 'جازان',
    countryAr: 'السعودية',
    lat: 16.8892,
    lon: 42.5511,
  ),
  ManualCity(
    nameAr: 'نجران',
    countryAr: 'السعودية',
    lat: 17.5656,
    lon: 44.2289,
  ),
  ManualCity(nameAr: 'ينبع', countryAr: 'السعودية', lat: 24.0895, lon: 38.0618),
  ManualCity(
    nameAr: 'الهفوف (الأحساء)',
    countryAr: 'السعودية',
    lat: 25.3833,
    lon: 49.5833,
  ),
  ManualCity(nameAr: 'دبي', countryAr: 'الإمارات', lat: 25.2048, lon: 55.2708),
  ManualCity(
    nameAr: 'أبوظبي',
    countryAr: 'الإمارات',
    lat: 24.4539,
    lon: 54.3773,
  ),
  ManualCity(
    nameAr: 'الشارقة',
    countryAr: 'الإمارات',
    lat: 25.3463,
    lon: 55.4209,
  ),
  ManualCity(nameAr: 'الدوحة', countryAr: 'قطر', lat: 25.2854, lon: 51.5310),
  ManualCity(nameAr: 'الكويت', countryAr: 'الكويت', lat: 29.3759, lon: 47.9774),
  ManualCity(
    nameAr: 'المنامة',
    countryAr: 'البحرين',
    lat: 26.2285,
    lon: 50.5860,
  ),
  ManualCity(nameAr: 'مسقط', countryAr: 'عُمان', lat: 23.5880, lon: 58.3829),
  ManualCity(nameAr: 'صنعاء', countryAr: 'اليمن', lat: 15.3694, lon: 44.1910),
  ManualCity(nameAr: 'عدن', countryAr: 'اليمن', lat: 12.7855, lon: 45.0187),
  ManualCity(nameAr: 'عمّان', countryAr: 'الأردن', lat: 31.9539, lon: 35.9106),
  ManualCity(nameAr: 'إربد', countryAr: 'الأردن', lat: 32.5556, lon: 35.8500),
  ManualCity(
    nameAr: 'الزرقاء',
    countryAr: 'الأردن',
    lat: 32.0728,
    lon: 36.0880,
  ),
  ManualCity(nameAr: 'القدس', countryAr: 'فلسطين', lat: 31.7683, lon: 35.2137),
  ManualCity(nameAr: 'غزة', countryAr: 'فلسطين', lat: 31.5017, lon: 34.4668),
  ManualCity(
    nameAr: 'رام الله',
    countryAr: 'فلسطين',
    lat: 31.9038,
    lon: 35.2034,
  ),
  ManualCity(nameAr: 'دمشق', countryAr: 'سوريا', lat: 33.5138, lon: 36.2765),
  ManualCity(nameAr: 'حلب', countryAr: 'سوريا', lat: 36.2021, lon: 37.1343),
  ManualCity(nameAr: 'بيروت', countryAr: 'لبنان', lat: 33.8938, lon: 35.5018),
  ManualCity(nameAr: 'طرابلس', countryAr: 'لبنان', lat: 34.4367, lon: 35.8497),
  ManualCity(nameAr: 'القاهرة', countryAr: 'مصر', lat: 30.0444, lon: 31.2357),
  ManualCity(
    nameAr: 'الإسكندرية',
    countryAr: 'مصر',
    lat: 31.2001,
    lon: 29.9187,
  ),
  ManualCity(nameAr: 'المنصورة', countryAr: 'مصر', lat: 31.0409, lon: 31.3785),
  ManualCity(nameAr: 'أسيوط', countryAr: 'مصر', lat: 27.1809, lon: 31.1837),
  ManualCity(nameAr: 'الأقصر', countryAr: 'مصر', lat: 25.6872, lon: 32.6396),
  ManualCity(nameAr: 'أسوان', countryAr: 'مصر', lat: 24.0889, lon: 32.8998),
  ManualCity(
    nameAr: 'الخرطوم',
    countryAr: 'السودان',
    lat: 15.5007,
    lon: 32.5599,
  ),
  ManualCity(nameAr: 'طرابلس', countryAr: 'ليبيا', lat: 32.8872, lon: 13.1913),
  ManualCity(nameAr: 'تونس', countryAr: 'تونس', lat: 36.8065, lon: 10.1815),
  ManualCity(
    nameAr: 'الجزائر',
    countryAr: 'الجزائر',
    lat: 36.7538,
    lon: 3.0588,
  ),
  ManualCity(nameAr: 'الرباط', countryAr: 'المغرب', lat: 34.0209, lon: -6.8416),
  ManualCity(
    nameAr: 'الدار البيضاء',
    countryAr: 'المغرب',
    lat: 33.5731,
    lon: -7.5898,
  ),
  ManualCity(
    nameAr: 'نواكشوط',
    countryAr: 'موريتانيا',
    lat: 18.0735,
    lon: -15.9582,
  ),
  ManualCity(nameAr: 'بغداد', countryAr: 'العراق', lat: 33.3152, lon: 44.3661),
  ManualCity(nameAr: 'البصرة', countryAr: 'العراق', lat: 30.5085, lon: 47.7804),
  ManualCity(nameAr: 'الموصل', countryAr: 'العراق', lat: 36.3350, lon: 43.1189),
  ManualCity(nameAr: 'أربيل', countryAr: 'العراق', lat: 36.1911, lon: 44.0092),
  ManualCity(nameAr: 'إسطنبول', countryAr: 'تركيا', lat: 41.0082, lon: 28.9784),
  ManualCity(
    nameAr: 'إسلام آباد',
    countryAr: 'باكستان',
    lat: 33.6844,
    lon: 73.0479,
  ),
  ManualCity(
    nameAr: 'كراتشي',
    countryAr: 'باكستان',
    lat: 24.8607,
    lon: 67.0011,
  ),
  ManualCity(nameAr: 'دكا', countryAr: 'بنغلاديش', lat: 23.8103, lon: 90.4125),
  ManualCity(
    nameAr: 'كوالالمبور',
    countryAr: 'ماليزيا',
    lat: 3.1390,
    lon: 101.6869,
  ),
];
