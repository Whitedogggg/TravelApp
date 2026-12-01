import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_snapshot_store.dart';

class SavedItinerariesScreen extends StatefulWidget {
  const SavedItinerariesScreen({
    super.key,
    required this.snapshotStore,
    this.onSelectSnapshot,
    this.onSnapshotsChanged,
    this.refreshVersion = 0,
    this.embeddedInShell = false,
  });

  final ItinerarySnapshotStore snapshotStore;
  final ValueChanged<SavedItinerarySnapshot>? onSelectSnapshot;
  final VoidCallback? onSnapshotsChanged;
  final int refreshVersion;
  final bool embeddedInShell;

  @override
  State<SavedItinerariesScreen> createState() => _SavedItinerariesScreenState();
}

class _SavedItinerariesScreenState extends State<SavedItinerariesScreen> {
  List<SavedItinerarySnapshot> _snapshots = const [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSnapshots();
  }

  @override
  void didUpdateWidget(covariant SavedItinerariesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) {
      _loadSnapshots();
    }
  }

  Future<void> _loadSnapshots() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final loaded = await widget.snapshotStore.listSnapshots();
      if (!mounted) return;
      setState(() {
        _snapshots = loaded;
        _isLoading = false;
      });
    } on MissingPluginException {
      if (!mounted) return;
      setState(() {
        _snapshots = const [];
        _isLoading = false;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteSnapshot(String snapshotId) async {
    await widget.snapshotStore.deleteSnapshot(snapshotId);
    await _loadSnapshots();
    widget.onSnapshotsChanged?.call();
  }

  void _handleOpenSnapshot(SavedItinerarySnapshot snapshot) {
    final callback = widget.onSelectSnapshot;
    if (callback != null) {
      callback(snapshot);
      return;
    }
    Navigator.of(context).pop(snapshot);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: widget.embeddedInShell ? Colors.transparent : null,
      appBar: AppBar(title: const Text('Itinerary đã lưu (Offline)')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Các snapshot lưu cục bộ trên thiết bị (không đồng bộ máy chủ trong MVP). '
              'Bạn có thể mở lại Itinerary offline mà không gọi AI.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          if (_isLoading)
            const Expanded(child: Center(child: CircularProgressIndicator()))
          else if (_errorMessage != null)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_errorMessage!),
                ),
              ),
            )
          else if (_snapshots.isEmpty)
            const Expanded(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Chưa có Itinerary nào được lưu offline.'),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                itemCount: _snapshots.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final snapshot = _snapshots[index];
                  final trip = snapshot.itinerary;
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => _handleOpenSnapshot(snapshot),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${trip.destinationName} • ${trip.daysCount} ngày',
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'BudgetMode: ${trip.budgetMode.wireValue} • '
                                    '${formatCurrency(trip.totalEstCost, trip.currency)}',
                                    style: theme.textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Đã lưu lúc ${formatSnapshotTimestamp(snapshot.savedAt)}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Xoá snapshot',
                                  onPressed: () =>
                                      _deleteSnapshot(snapshot.snapshotId),
                                  icon: const Icon(Icons.delete_outline),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      _handleOpenSnapshot(snapshot),
                                  child: const Text('Mở offline'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
