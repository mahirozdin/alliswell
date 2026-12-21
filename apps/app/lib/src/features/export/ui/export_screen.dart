import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/i18n.dart';
import '../../../theme/tokens.dart';
import '../../../widgets/route_leading.dart';
import '../../../widgets/sheets.dart';
import '../../../widgets/status_views.dart';
import '../../notes/ui/note_export.dart' show ExportFormat, ExportReadySheet;
import '../providers.dart';

class _ZipFormat implements ExportFormat {
  const _ZipFormat();

  @override
  String get extension => 'zip';
  @override
  String get mimeType => 'application/zip';
  @override
  String get label => 'export.formatZip'.tr();
}

/// Settings ▸ Data ▸ Export everything (OPH-506, DESIGN §32 S8): what the file
/// holds, what it does not, and the one button. The ways out are the note
/// export's own sheet (§27 E3).
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends ConsumerState<ExportScreen> {
  bool _working = false;
  String? _error;

  Future<void> _create() async {
    setState(() {
      _working = true;
      _error = null;
    });
    AccountExport? export;
    String? error;
    try {
      export = await ref.read(accountExporterProvider)();
    } on ExportNotReady {
      error = 'export.notReady'.tr();
    } on Object {
      error = 'export.failed'.tr();
    }
    if (!mounted) return;
    setState(() {
      _working = false;
      _error = error;
    });
    if (export case final file?) {
      await showAwSheet<void>(
        context,
        builder: (_) => ExportReadySheet(
          bytes: file.bytes,
          filename: file.filename,
          format: const _ZipFormat(),
          failedMessage: 'export.failed'.tr(),
          notice: exportNotice(stale: file.stale, missing: file.missing),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget line(IconData icon, String text, {Key? key}) => Padding(
      padding: const EdgeInsets.only(top: AwSpace.x3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: AwSpace.x3),
          Expanded(
            child: Text(text, key: key, style: theme.textTheme.bodyMedium),
          ),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        leading: awRouteLeading(context),
        title: Text('export.title'.tr()),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            key: const Key('export-screen'),
            padding: awListPadding(context, top: AwSpace.x2),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AwSpace.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'export.intro'.tr(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AwSpace.x4),
                      Text(
                        'export.contents'.tr(),
                        style: theme.textTheme.titleSmall,
                      ),
                      line(Icons.checklist_outlined, 'export.tasks'.tr()),
                      line(Icons.sell_outlined, 'export.projects'.tr()),
                      line(Icons.description_outlined, 'export.notes'.tr()),
                      const SizedBox(height: AwSpace.x3),
                      const Divider(),
                      line(
                        Icons.attach_file,
                        'export.attachments'.tr(),
                        key: const Key('export-attachments'),
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: AwSpace.x4),
                        AwInlineError(
                          message: error,
                          textKey: const Key('export-error'),
                        ),
                      ],
                      const SizedBox(height: AwSpace.x4),
                      FilledButton.icon(
                        key: const Key('export-create'),
                        onPressed: _working ? null : _create,
                        icon: _working
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.folder_zip_outlined),
                        label: Text(
                          _working
                              ? 'export.working'.tr()
                              : 'export.action'.tr(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
