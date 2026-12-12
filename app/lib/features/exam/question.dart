import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../models/course.dart';

export '../../models/course.dart' show Option, Question;

/// The course's exam questions (the `questions` list of its file).
final questionsProvider = Provider.family<List<Question>, String>((ref, id) {
  return ref.watch(courseProvider(id))?.questions ?? const [];
});
