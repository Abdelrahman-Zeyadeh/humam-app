import 'manual_cities.dart';

/// طريقة الحساب المقترحة حسب الدولة — تُستخدم كاختيار مبدئي في نافذة
/// أول تشغيل فقط، ويستطيع المستخدم تغييرها بحرّية لاحقاً.
const Map<String, String> kCountryCalculationMethods = {
  'السعودية': 'ummAlQura',
  'اليمن': 'ummAlQura',
  'الأردن': 'jordan',
  'الكويت': 'kuwait',
  'قطر': 'qatar',
  'الإمارات': 'gulfRegion',
  'البحرين': 'gulfRegion',
  'عُمان': 'gulfRegion',
  'مصر': 'egyptian',
  'السودان': 'egyptian',
  'سوريا': 'egyptian',
  'لبنان': 'egyptian',
  'فلسطين': 'egyptian',
  'العراق': 'egyptian',
  'ليبيا': 'egyptian',
  'تونس': 'muslimWorldLeague',
  'الجزائر': 'muslimWorldLeague',
  'المغرب': 'muslimWorldLeague',
  'موريتانيا': 'muslimWorldLeague',
  'تركيا': 'muslimWorldLeague',
  'ماليزيا': 'muslimWorldLeague',
  'إندونيسيا': 'muslimWorldLeague',
  'باكستان': 'karachi',
  'الهند': 'karachi',
  'بنغلاديش': 'karachi',
  'أفغانستان': 'karachi',
  'الولايات المتحدة': 'northAmerica',
  'كندا': 'northAmerica',
};

/// يقترح مفتاح طريقة حساب من `kCalculationMethods` اعتماداً على اسم
/// المدينة المحفوظ. اسم المدينة اليدوي مطابق لـ[kManualCities]، واسم GPS
/// يأتي من Reverse Geocoding بصيغة "المدينة، الدولة". الافتراضي أم القرى
/// عند عدم التعرّف على البلد.
String defaultCalculationMethodFor({String? cityName}) {
  if (cityName == null || cityName.trim().isEmpty) return 'ummAlQura';
  final name = cityName.trim();

  for (final city in kManualCities) {
    if (name.contains(city.nameAr)) {
      return kCountryCalculationMethods[city.countryAr] ?? 'ummAlQura';
    }
  }

  for (final entry in kCountryCalculationMethods.entries) {
    if (name.contains(entry.key)) return entry.value;
  }

  return 'ummAlQura';
}
