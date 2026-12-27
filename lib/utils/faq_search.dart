import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;

/// On-device FAQ answering — replaces the dead cleartext EC2 Flask server
/// (`ML Integration/app.py`). It indexes the bundled Mental Health FAQ dataset
/// with TF-IDF and returns the answer whose question is most similar (cosine)
/// to the user's query. Fully offline, no network, no native ML runtime.
class FaqSearch {
  FaqSearch._();
  static final FaqSearch instance = FaqSearch._();

  static const String _assetPath = 'assets/faq/mental_health_faq.json';

  /// Cosine score below which we have no confident match.
  static const double _minScore = 0.06;

  static const String fallback =
      "I couldn't find a good answer for that. Try rephrasing your question — "
      "I can help with mental-health topics.";

  bool _ready = false;
  final List<String> _questions = <String>[];
  final List<String> _answers = <String>[];
  final List<Map<String, double>> _docVectors = <Map<String, double>>[];
  final Map<String, double> _idf = <String, double>{};

  // Common English stopwords (mirrors the server's nltk stopword removal).
  static const Set<String> _stopwords = <String>{
    'a', 'about', 'above', 'after', 'again', 'against', 'all', 'am', 'an',
    'and', 'any', 'are', 'aren', "aren't", 'as', 'at', 'be', 'because', 'been',
    'before', 'being', 'below', 'between', 'both', 'but', 'by', 'can', 'couldn',
    'd', 'did', 'didn', 'do', 'does', 'doesn', 'doing', 'don', 'down', 'during',
    'each', 'few', 'for', 'from', 'further', 'had', 'hadn', 'has', 'hasn',
    'have', 'haven', 'having', 'he', 'her', 'here', 'hers', 'herself', 'him',
    'himself', 'his', 'how', 'i', 'if', 'in', 'into', 'is', 'isn', 'it', "it's",
    'its', 'itself', 'just', 'll', 'm', 'ma', 'me', 'mightn', 'more', 'most',
    'mustn', 'my', 'myself', 'needn', 'no', 'nor', 'not', 'now', 'o', 'of',
    'off', 'on', 'once', 'only', 'or', 'other', 'our', 'ours', 'ourselves',
    'out', 'over', 'own', 're', 's', 'same', 'shan', 'she', "she's", 'should',
    "should've", 'shouldn', 'so', 'some', 'such', 't', 'than', 'that', "that'll",
    'the', 'their', 'theirs', 'them', 'themselves', 'then', 'there', 'these',
    'they', 'this', 'those', 'through', 'to', 'too', 'under', 'until', 'up',
    've', 'very', 'was', 'wasn', 'we', 'were', 'weren', 'what', 'when', 'where',
    'which', 'while', 'who', 'whom', 'why', 'will', 'with', 'won', 'wouldn',
    'y', 'you', "you'd", "you'll", "you're", "you've", 'your', 'yours',
    'yourself', 'yourselves',
  };

  /// Returns the best-matching FAQ answer for [query], or [fallback].
  Future<String> answer(String query) async {
    await _ensureLoaded();
    final queryVec = _vectorize(_tokenize(query));
    if (queryVec.isEmpty) return fallback;

    var bestScore = 0.0;
    var bestIndex = -1;
    for (var i = 0; i < _docVectors.length; i++) {
      final score = _cosine(queryVec, _docVectors[i]);
      if (score > bestScore) {
        bestScore = score;
        bestIndex = i;
      }
    }
    if (bestIndex == -1 || bestScore < _minScore) return fallback;
    return _answers[bestIndex];
  }

  /// The first [count] questions with their answers, for browsing.
  Future<List<({String question, String answer})>> common(int count) async {
    await _ensureLoaded();
    return [
      for (var i = 0; i < _questions.length && i < count; i++)
        (question: _questions[i], answer: _answers[i])
    ];
  }

  Future<void> _ensureLoaded() async {
    if (_ready) return;
    final raw = await rootBundle.loadString(_assetPath);
    final List<dynamic> data = jsonDecode(raw) as List<dynamic>;

    final docTokens = <List<String>>[];
    for (final item in data) {
      final map = item as Map<String, dynamic>;
      _answers.add((map['answer'] ?? '').toString());
      _questions.add((map['question'] ?? '').toString());
      docTokens.add(_tokenize(_questions.last));
    }

    // Document frequency per term.
    final df = <String, int>{};
    for (final tokens in docTokens) {
      for (final term in tokens.toSet()) {
        df[term] = (df[term] ?? 0) + 1;
      }
    }
    // Smoothed inverse document frequency (sklearn-style).
    final n = docTokens.length;
    df.forEach((term, d) {
      _idf[term] = log((1 + n) / (1 + d)) + 1;
    });

    for (final tokens in docTokens) {
      _docVectors.add(_vectorize(tokens));
    }
    _ready = true;
  }

  /// Lowercase, strip non-alphanumerics, drop stopwords.
  List<String> _tokenize(String text) {
    final cleaned = text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    return cleaned
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty && !_stopwords.contains(t))
        .toList();
  }

  /// L2-normalized TF-IDF vector (term -> weight) for a token list. Terms with
  /// no corpus IDF (unseen at index time) are ignored.
  Map<String, double> _vectorize(List<String> tokens) {
    if (tokens.isEmpty) return const <String, double>{};
    final tf = <String, int>{};
    for (final t in tokens) {
      tf[t] = (tf[t] ?? 0) + 1;
    }
    final vec = <String, double>{};
    tf.forEach((term, count) {
      final idf = _idf[term];
      if (idf != null) vec[term] = count * idf;
    });
    var norm = 0.0;
    for (final w in vec.values) {
      norm += w * w;
    }
    norm = sqrt(norm);
    if (norm == 0) return const <String, double>{};
    vec.updateAll((_, v) => v / norm);
    return vec;
  }

  /// Both vectors are L2-normalized, so cosine == dot product.
  double _cosine(Map<String, double> a, Map<String, double> b) {
    final small = a.length <= b.length ? a : b;
    final large = a.length <= b.length ? b : a;
    var dot = 0.0;
    small.forEach((term, w) {
      final other = large[term];
      if (other != null) dot += w * other;
    });
    return dot;
  }
}
