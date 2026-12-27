import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:embelia/core/logger.dart';
import 'package:embelia/features/help/faq_search.dart';

part 'help_state.dart';

class HelpCubit extends Cubit<HelpState> {
  HelpCubit(this._search) : super(HelpIdle());

  final FaqSearch _search;

  Future<List<({String question, String answer})>> common(int count) =>
      _search.common(count);

  Future<void> ask(String question) async {
    emit(HelpLoading());
    try {
      emit(HelpLoaded(await _search.answer(question)));
    } catch (e) {
      logger.e('Help search failed: $e');
      emit(HelpLoaded(FaqSearch.fallback));
    }
  }
}
