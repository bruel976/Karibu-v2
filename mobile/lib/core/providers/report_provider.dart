import 'package:flutter_riverpod/flutter_riverpod.dart';

class GeneratedReport {
  final String id;
  final String name;
  final DateTime generatedAt;
  final String type;
  final int sizeKb;

  const GeneratedReport({
    required this.id,
    required this.name,
    required this.generatedAt,
    required this.type,
    required this.sizeKb,
  });
}

class ReportHistoryController extends Notifier<List<GeneratedReport>> {
  @override
  List<GeneratedReport> build() => const [];

  void add(GeneratedReport r) {
    state = [r, ...state];
  }
}

final reportHistoryProvider =
    NotifierProvider<ReportHistoryController, List<GeneratedReport>>(
        ReportHistoryController.new);
