import 'dart:typed_data';

import 'api_client.dart';

/// Statuts d'une demande de rapport, tels que renvoyés par l'API
/// (`App\Models\ReportJob`). Le file worker passe par pending → running →
/// done, ou failed en cas d'échec.
class ReportJobStatus {
  static const String enAttente = 'pending';
  static const String enCours = 'running';
  static const String termine = 'done';
  static const String echec = 'failed';
}

class GenerateReportInput {
  final String type;
  final String dateDebut;
  final String dateFin;
  final List<String> employes;
  final String format;
  final GenerateReportOptions options;

  const GenerateReportInput({
    required this.type,
    required this.dateDebut,
    required this.dateFin,
    required this.employes,
    required this.format,
    required this.options,
  });

  Map<String, dynamic> toJson() => {
        'type': type,
        'start_date': dateDebut,
        'end_date': dateFin,
        'employee_ids': employes,
        'format': format,
        'options': options.toJson(),
      };
}

class GenerateReportOptions {
  final bool inclureSignatures;
  final bool inclureStatistiques;

  const GenerateReportOptions({
    this.inclureSignatures = true,
    this.inclureStatistiques = true,
  });

  Map<String, dynamic> toJson() => {
        'include_signatures': inclureSignatures,
        'include_statistics': inclureStatistiques,
      };
}

/// Résultat d'une demande terminée : métadonnées du fichier produit. Le
/// téléchargement proprement dit se fait par [ReportApi.downloadReportJob] —
/// l'API ne renvoie jamais d'URL, seulement ces métadonnées.
class ReportJobResult {
  final String? format;
  final int? sizeBytes;
  final String? expiresAt;

  const ReportJobResult({
    this.format,
    this.sizeBytes,
    this.expiresAt,
  });

  factory ReportJobResult.fromJson(Map<String, dynamic> json) =>
      ReportJobResult(
        format: json['format'] as String?,
        sizeBytes: (json['size_bytes'] as num?)?.toInt(),
        expiresAt: json['expires_at'] as String?,
      );
}

class ReportJob {
  final String jobId;
  final String status;
  final int? progress;
  final String? error;
  final ReportJobResult? result;

  const ReportJob({
    required this.jobId,
    required this.status,
    this.progress,
    this.error,
    this.result,
  });

  factory ReportJob.fromJson(Map<String, dynamic> json) => ReportJob(
        jobId: (json['job_id'] as String?) ?? '',
        status: (json['status'] as String?) ?? ReportJobStatus.enAttente,
        progress: (json['progress'] as num?)?.toInt(),
        error: json['error'] as String?,
        result: json['result'] is Map<String, dynamic>
            ? ReportJobResult.fromJson(json['result'] as Map<String, dynamic>)
            : null,
      );
}

class ReportApi {
  ReportApi(this._client);
  final ApiClient _client;

  /// Rapport mensuel rendu sur-le-champ : le PDF arrive directement en corps
  /// de réponse. `mois` au format 'YYYY-MM', `employeId` identifiant UUID
  /// ('all' ou absent = tous les employés du tenant).
  Future<Uint8List> downloadRapportMensuel({
    required String mois,
    String? employeId,
  }) {
    return _client.getBytes(
      '/tenant/reports/monthly',
      query: {
        'month': mois,
        if (employeId != null && employeId.isNotEmpty)
          'employee_id': employeId,
      },
    );
  }

  /// Met en file une demande de rapport sur plage libre. Réponse 202 : le job
  /// renvoyé ne porte que l'identifiant et le statut initial, l'avancement se
  /// suit par [getReportJobStatus].
  Future<ReportJob> generateReport(GenerateReportInput input) async {
    final res = await _client.post('/tenant/reports', input.toJson());
    return ReportJob.fromJson((res['data'] as Map<String, dynamic>?) ?? const {});
  }

  Future<ReportJob> getReportJobStatus(String jobId) async {
    final res = await _client.get('/tenant/reports/$jobId/status');
    return ReportJob.fromJson((res['data'] as Map<String, dynamic>?) ?? const {});
  }

  /// Fichier d'un rapport terminé, en corps brut de réponse. Peut refuser un
  /// 409 JOB_NOT_READY (job encore en cours ou échoué) ou un 404
  /// JOB_EXPIRED / REPORT_FILE_MISSING.
  Future<Uint8List> downloadReportJob(String jobId) {
    return _client.getBytes('/tenant/reports/$jobId/download');
  }
}
