import 'package:flutter_test/flutter_test.dart';
import 'package:ytm_mobile/src/audio/media_item.dart';
import 'package:ytm_mobile/src/audio/queue_state.dart';

MediaItem _item(String id) => MediaItem(id: id, title: 'Track $id');

QueueState _queue(List<String> ids, int current) {
  final state = QueueState();
  state.setAll(ids.map(_item).toList(), current);
  return state;
}

void main() {
  test('shuffle history follows duplicate occurrences across queue edits', () {
    final state = _queue(['a', 'b', 'a'], 2);
    state.rememberCurrent();
    state.currentIndex = 0;
    state.rememberCurrent();
    state.playNext(_item('x'));
    state.move(3, 1);
    state.removeAt(0);
    expect(state.takePrevious(), 0);
    expect(state.takePrevious(), isNull);
  });
  group('setAll', () {
    test('stores tracks and the selected index', () {
      final state = _queue(['a', 'b', 'c'], 1);
      expect(state.items.map((i) => i.id), ['a', 'b', 'c']);
      expect(state.currentIndex, 1);
      expect(state.current?.id, 'b');
    });

    test('clamps a start index past the end', () {
      final state = QueueState();
      state.setAll([_item('a')], 7);
      expect(state.currentIndex, 0);
    });
  });

  group('add and playNext', () {
    test('add appends without changing the current track', () {
      final state = _queue(['a', 'b'], 0);
      state.add(_item('c'));
      expect(state.items.map((i) => i.id), ['a', 'b', 'c']);
      expect(state.currentIndex, 0);
    });

    test('playNext inserts directly after the current track', () {
      final state = _queue(['a', 'b', 'c'], 1);
      state.playNext(_item('x'));
      expect(state.items.map((i) => i.id), ['a', 'b', 'x', 'c']);
      expect(state.current?.id, 'b');
    });

    test('playNext appends when there is no current track', () {
      final state = QueueState();
      state.playNext(_item('x'));
      expect(state.items.single.id, 'x');
      expect(state.currentIndex, -1);
    });
  });

  group('removeAt', () {
    test('removing before the current track shifts the index down', () {
      final state = _queue(['a', 'b', 'c'], 2);
      final removal = state.removeAt(0);
      expect(state.items.map((i) => i.id), ['b', 'c']);
      expect(state.currentIndex, 1);
      expect(state.current?.id, 'c');
      expect(removal?.wasCurrent, isFalse);
    });

    test('removing after the current track leaves the index alone', () {
      final state = _queue(['a', 'b', 'c'], 0);
      state.removeAt(2);
      expect(state.items.map((i) => i.id), ['a', 'b']);
      expect(state.currentIndex, 0);
    });

    test('removing the current track selects the next one', () {
      final state = _queue(['a', 'b', 'c'], 1);
      final removal = state.removeAt(1);
      expect(state.items.map((i) => i.id), ['a', 'c']);
      expect(state.currentIndex, 1);
      expect(state.current?.id, 'c');
      expect(removal?.wasCurrent, isTrue);
      expect(removal?.nowEmpty, isFalse);
    });

    test('removing the current last track selects the new last one', () {
      final state = _queue(['a', 'b'], 1);
      state.removeAt(1);
      expect(state.currentIndex, 0);
      expect(state.current?.id, 'a');
    });

    test('removing the only track empties the queue', () {
      final state = _queue(['a'], 0);
      final removal = state.removeAt(0);
      expect(state.items, isEmpty);
      expect(state.currentIndex, -1);
      expect(removal?.nowEmpty, isTrue);
    });

    test('out-of-range indices change nothing', () {
      final state = _queue(['a'], 0);
      expect(state.removeAt(4), isNull);
      expect(state.removeAt(-1), isNull);
      expect(state.items.single.id, 'a');
      expect(state.currentIndex, 0);
    });
  });

  group('move', () {
    test('repeated inserts have stable identities and undo preserves selection', () {
      final state = _queue(['a'], 0);
      final current = state.current!;
      state.add(current);
      final copy = state.items.last;
      expect(copy, isNot(same(current)));
      state.removeAt(1);
      state.insertAtIndex(0, copy);
      expect(state.current, same(current));
      expect(state.currentIndex, 1);
    });
    test('keeps the selected occurrence when the same song appears twice', () {
      final state = _queue(['a', 'a', 'b'], 1);
      final selected = state.current;
      state.move(1, 2);
      expect(state.current, same(selected));
      expect(state.currentIndex, 2);
    });

    test('keeps the current track selected', () {
      final state = _queue(['a', 'b', 'c'], 0);
      state.move(0, 2);
      expect(state.items.map((i) => i.id), ['b', 'c', 'a']);
      expect(state.current?.id, 'a');
      expect(state.currentIndex, 2);
    });

    test('moving another track keeps the current index on the same item', () {
      final state = _queue(['a', 'b', 'c'], 1);
      state.move(0, 2);
      expect(state.items.map((i) => i.id), ['b', 'c', 'a']);
      expect(state.current?.id, 'b');
    });

    test('rejects invalid moves', () {
      final state = _queue(['a', 'b'], 0);
      state.move(0, 9);
      state.move(-1, 1);
      expect(state.items.map((i) => i.id), ['a', 'b']);
    });
  });

  group('clear', () {
    test('drops every track and the selection', () {
      final state = _queue(['a', 'b'], 1);
      state.clear();
      expect(state.items, isEmpty);
      expect(state.currentIndex, -1);
      expect(state.current, isNull);
    });
  });
}
