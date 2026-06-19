import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';

import '../../utils/faq_search.dart';

part 'faq_provider_state.dart';

class FaqProviderCubit extends Cubit<FaqProviderState> {
  FaqProviderCubit() : super(FaqProviderInitial());

  // Variable to store the answer
  static String _answer = "Mental Health";

  String get answer => _answer;

  // Answer the query on-device via TF-IDF retrieval over the bundled FAQ
  // dataset (no network — replaces the old cleartext EC2 server).
  Future getFAQAnswer(question) async {
    emit(FaqProviderLoading());
    try {
      final result = await FaqSearch.instance.answer(question.toString());
      _answer = result;
      emit(FaqProviderLoaded(result));
      return result;
    } catch (e) {
      _answer = "Error";
      emit(FaqProviderLoaded("Error"));
      return "Error";
    }
  }
}
