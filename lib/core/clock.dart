import 'package:flutter_riverpod/flutter_riverpod.dart';

/// الساعة الحالية القابلة للاستبدال.
///
/// بعض الواجهات (رأس الرئيسية، بطاقات "اليوم"، عدّاد الصلاة) تعتمد على
/// `DateTime.now()` مباشرة، فتجعل لقطات Golden تتغيّر كل دقيقة/يوم/فترة
/// من اليوم وتفشل بلا أي تعديل فعلي بالكود. اختبارات Golden تستبدلها عبر
/// `clockProvider.overrideWithValue(() => تاريخ_ثابت)` فتصبح حتمية.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
