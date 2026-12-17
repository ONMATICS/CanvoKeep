import 'package:material_ui/material_ui.dart';

import '../application/conversation_view.dart';
import 'widgets/message_row_tile.dart';

const _loadThreshold = 900.0;
const _jumpThreshold = 1200.0;
const _centerKey = ValueKey<String>('conversation-center');

class VisibleItemRegistry {
  final Map<int, BuildContext> _items = {};

  void register(int id, BuildContext context) => _items[id] = context;

  void unregister(int id, BuildContext context) {
    if (identical(_items[id], context)) _items.remove(id);
  }

  int? topVisible(RenderBox viewport) {
    int? bestId;
    var bestTop = double.infinity;
    final height = viewport.size.height;

    for (final entry in _items.entries) {
      final context = entry.value;
      if (!context.mounted) continue;
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;

      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final bottom = top + box.size.height;
      if (bottom <= 4 || top >= height) continue;
      if (top < bestTop) {
        bestTop = top;
        bestId = entry.key;
      }
    }
    return bestId;
  }
}

class _ItemProbe extends StatefulWidget {
  const _ItemProbe({
    super.key,
    required this.id,
    required this.registry,
    required this.child,
  });

  final int id;
  final VisibleItemRegistry registry;
  final Widget child;

  @override
  State<_ItemProbe> createState() => _ItemProbeState();
}

class _ItemProbeState extends State<_ItemProbe> {
  @override
  void initState() {
    super.initState();
    widget.registry.register(widget.id, context);
  }

  @override
  void dispose() {
    widget.registry.unregister(widget.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class MessageListView extends StatefulWidget {
  const MessageListView({
    super.key,
    required this.view,
    required this.ownerSender,
    this.isGroupConversation = false,
    required this.onLoadOlder,
    required this.onLoadNewer,
    required this.onTopVisible,
    required this.onJumpToLatest,
    this.highlightId,
  });

  final ConversationView view;
  final String? ownerSender;
  final bool isGroupConversation;
  final VoidCallback onLoadOlder;
  final VoidCallback onLoadNewer;
  final ValueChanged<int> onTopVisible;
  final VoidCallback onJumpToLatest;
  final int? highlightId;

  @override
  State<MessageListView> createState() => _MessageListViewState();
}

class _MessageListViewState extends State<MessageListView> {
  final VisibleItemRegistry _registry = VisibleItemRegistry();
  final Stopwatch _clock = Stopwatch()..start();
  int _lastReportMs = 0;
  bool _userScrolled = false;
  bool _showJump = false;

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;

    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _userScrolled = true;
    }
    _maybeLoadMore(notification.metrics);

    if (notification is ScrollUpdateNotification) {
      _updateJumpButton(notification.metrics);
      final now = _clock.elapsedMilliseconds;
      if (now - _lastReportMs > 600) {
        _lastReportMs = now;
        _reportTopVisible();
      }
    } else if (notification is ScrollEndNotification) {
      _reportTopVisible();
    }
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    if (notification.depth != 0) return false;
    _maybeLoadMore(notification.metrics);
    return false;
  }

  void _maybeLoadMore(ScrollMetrics metrics) {
    final view = widget.view;
    if (view.hasOlder &&
        !view.loadingOlder &&
        metrics.extentBefore < _loadThreshold) {
      widget.onLoadOlder();
    }
    if (view.hasNewer &&
        !view.loadingNewer &&
        metrics.extentAfter < _loadThreshold) {
      widget.onLoadNewer();
    }
  }

  void _updateJumpButton(ScrollMetrics metrics) {
    final show = widget.view.hasNewer || metrics.extentAfter > _jumpThreshold;
    if (show != _showJump) setState(() => _showJump = show);
  }

  void _reportTopVisible() {
    if (!_userScrolled) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final id = _registry.topVisible(box);
    if (id != null) widget.onTopVisible(id);
  }

  Widget _tile(int index) {
    final view = widget.view;
    final row = view.rows[index];
    return _ItemProbe(
      key: ValueKey(row.message.id),
      id: row.message.id,
      registry: _registry,
      child: MessageRowTile(
        row: row,
        ownerSender: widget.ownerSender,
        isGroupConversation: widget.isGroupConversation,
        isNewest: index == view.rows.length - 1 && !view.hasNewer,
        isOldest: index == 0 && !view.hasOlder,
        highlighted: row.message.id == widget.highlightId,
      ),
    );
  }

  Widget? _buildOlder(BuildContext context, int i) {
    final view = widget.view;
    if (i >= view.centerIndex) return const _EdgeLoader();
    return _tile(view.centerIndex - 1 - i);
  }

  Widget? _buildForward(BuildContext context, int i) {
    final view = widget.view;
    final count = view.rows.length - view.centerIndex;
    if (i >= count) return const _EdgeLoader();
    return _tile(view.centerIndex + i);
  }

  @override
  Widget build(BuildContext context) {
    final view = widget.view;
    final olderCount = view.centerIndex + (view.hasOlder ? 1 : 0);
    final forwardCount =
        view.rows.length - view.centerIndex + (view.hasNewer ? 1 : 0);

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetrics,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            CustomScrollView(
              center: _centerKey,
              anchor: view.anchored ? view.anchorFraction : 1.0,
              slivers: [
                SliverList(
                  delegate: SliverChildBuilderDelegate(
                    _buildOlder,
                    childCount: olderCount,
                  ),
                ),
                SliverList(
                  key: _centerKey,
                  delegate: SliverChildBuilderDelegate(
                    _buildForward,
                    childCount: forwardCount,
                  ),
                ),
              ],
            ),
            if (_showJump)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton.small(
                  heroTag: null,
                  tooltip: 'Jump to latest',
                  onPressed: widget.onJumpToLatest,
                  child: const Icon(Icons.keyboard_double_arrow_down),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EdgeLoader extends StatelessWidget {
  const _EdgeLoader();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 48,
      child: Center(
        child: SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}
