import 'package:material_ui/material_ui.dart';

import 'platform_install_banner_logic.dart';

abstract interface class InstallBannerStore {
  bool wasDismissed();

  void dismiss();
}

class InstallationBannerContent extends StatefulWidget {
  const InstallationBannerContent({
    super.key,
    required this.target,
    required this.store,
    required this.onDownload,
    this.apkUrl,
  });

  final InstallBannerTarget target;
  final InstallBannerStore store;
  final ValueChanged<String> onDownload;
  final String? apkUrl;

  @override
  State<InstallationBannerContent> createState() =>
      _InstallationBannerContentState();
}

class _InstallationBannerContentState extends State<InstallationBannerContent> {
  late bool _dismissed = widget.store.wasDismissed();

  void _dismiss() {
    widget.store.dismiss();
    setState(() => _dismissed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isAndroid = widget.target == InstallBannerTarget.android;

    return Material(
      color: scheme.primaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 5, 8, 5),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      isAndroid ? 'Install Android App' : 'Install Canvokeep',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      isAndroid
                          ? widget.apkUrl == null
                                ? 'APK release is not available yet.'
                                : 'Download the APK; Android will ask you to install it.'
                          : 'In Safari, tap Share, then Add to Home Screen.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAndroid)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: FilledButton.tonal(
                    onPressed: widget.apkUrl == null
                        ? null
                        : () => widget.onDownload(widget.apkUrl!),
                    child: const Text('Install Android App'),
                  ),
                ),
              IconButton(
                tooltip: 'Dismiss install banner',
                visualDensity: VisualDensity.compact,
                onPressed: _dismiss,
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
