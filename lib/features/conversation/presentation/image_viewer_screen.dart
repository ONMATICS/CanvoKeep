import 'dart:io';

import 'package:material_ui/material_ui.dart';

class ImageViewerScreen extends StatefulWidget {
  const ImageViewerScreen({super.key, required this.file, required this.title});

  final File file;
  final String title;

  @override
  State<ImageViewerScreen> createState() => _ImageViewerScreenState();
}

class _ImageViewerScreenState extends State<ImageViewerScreen> {
  late final bool _exists = widget.file.existsSync();
  bool _showChrome = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: _showChrome ? AppBar(
        backgroundColor: Colors.black54,
        foregroundColor: Colors.white,
        title: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ) : null,
      body: _exists
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _showChrome = !_showChrome),
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Image.file(
                    widget.file,
                    fit: BoxFit.contain,
                    cacheWidth: 2400,
                    errorBuilder: (context, error, stack) => const _ViewerError(),
                  ),
                ),
              ),
            )
          : const _ViewerError(),
    );
  }
}

class _ViewerError extends StatelessWidget {
  const _ViewerError();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.broken_image_outlined, color: Colors.white70, size: 48),
          SizedBox(height: 12),
          Text('This image can’t be opened.', style: TextStyle(color: Colors.white70)),
        ],
      ),
    );
  }
}
