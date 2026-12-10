/// Pure queue bookkeeping: no audio, platform channels or network involved.
///
/// [PlayerController] delegates to this so the editing rules are unit-testable.
library;

import 'media_item.dart';

/// What a removal changed for the current track.
class QueueRemoval {
  final bool wasCurrent;
  final bool nowEmpty;

  const QueueRemoval({required this.wasCurrent, required this.nowEmpty});
}

class QueueState {
  final List<MediaItem> items = [];
  int currentIndex = -1;

  MediaItem? get current =>
      currentIndex >= 0 && currentIndex < items.length ? items[currentIndex] : null;

  /// Replace the queue and select [startIndex] (clamped to the list).
  void setAll(List<MediaItem> tracks, int startIndex) {
    items
      ..clear()
      ..addAll(tracks);
    currentIndex = items.isEmpty ? -1 : startIndex.clamp(0, items.length - 1);
  }

  /// Append without disturbing the current track.
  void add(MediaItem item) {
    items.add(item);
  }

  /// Insert directly after the current track, or append when idle.
  void playNext(MediaItem item) {
    final insertAt = currentIndex >= 0 ? currentIndex + 1 : items.length;
    items.insert(insertAt.clamp(0, items.length), item);
  }

  /// Remove [index], keeping the selection on the same item where possible.
  /// Returns null for an out-of-range index.
  QueueRemoval? removeAt(int index) {
    if (index < 0 || index >= items.length) return null;
    final wasCurrent = index == currentIndex;
    items.removeAt(index);
    if (items.isEmpty) {
      currentIndex = -1;
      return const QueueRemoval(wasCurrent: true, nowEmpty: true);
    }
    if (index < currentIndex) currentIndex--;
    if (wasCurrent && currentIndex >= items.length) {
      currentIndex = items.length - 1;
    }
    return QueueRemoval(wasCurrent: wasCurrent, nowEmpty: false);
  }

  /// Move an item, keeping the current track selected.
  void move(int from, int to) {
    if (from < 0 || from >= items.length) return;
    if (to < 0 || to >= items.length || from == to) return;
    final item = items.removeAt(from);
    items.insert(to, item);
    if (currentIndex == from) {
      currentIndex = to;
    } else if (from < currentIndex && currentIndex <= to) {
      currentIndex--;
    } else if (to <= currentIndex && currentIndex < from) {
      currentIndex++;
    }
  }

  void clear() {
    items.clear();
    currentIndex = -1;
  }
}
