import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'object_store.dart';

/// The most recently placed objects, newest first, as `<packId>|<key>`.
const kObjectRecentKey = 'amaze.objects.recent';

/// How often each object was placed: a JSON map of `<packId>|<key>` to a
/// count.
const kObjectUsageKey = 'amaze.objects.usage';

/// When each object was last placed: a JSON map of `<packId>|<key>` to
/// milliseconds since the epoch. Used to sort by "Recently used".
const kObjectLastUsedKey = 'amaze.objects.lastUsed';

/// How many objects the Recent section keeps.
const kObjectRecentLimit = 12;

/// The local placement history of the object library: what was placed
/// recently and how often. It only lives in the shared preferences of this
/// device and is never sent anywhere.
///
/// Only successful placements count: [recordPlacement] is called after the
/// document bloc got the new elements (a tap, a drop, or a door or window
/// that went into a wall), never for previews or cancelled drags.
@immutable
class ObjectHistory {
  const ObjectHistory({
    this.recent = const [],
    this.usage = const {},
    this.lastUsed = const {},
  });

  /// Placed objects, newest first, at most [kObjectRecentLimit], unique.
  final List<String> recent;

  /// Placements per object.
  final Map<String, int> usage;

  /// When each object was last placed, in milliseconds since the epoch.
  final Map<String, int> lastUsed;

  /// The latest history. Listen to it to show changes.
  static final ValueNotifier<ObjectHistory> changes = ValueNotifier(
    const ObjectHistory(),
  );

  static bool _loaded = false;

  /// The last pending read or write; the next one waits for it, so no
  /// change is lost. Null when nothing is pending.
  static Future<void>? _queue;

  int usageOf(String id) => usage[id] ?? 0;

  /// [id] placed at [time]: first in [recent] and counted once more.
  ObjectHistory placed(String id, DateTime time) => ObjectHistory(
    recent: [
      id,
      ...recent.where((e) => e != id),
    ].take(kObjectRecentLimit).toList(),
    usage: {...usage, id: usageOf(id) + 1},
    lastUsed: {...lastUsed, id: time.millisecondsSinceEpoch},
  );

  /// The entries of [ids] that exist in [packs], in the order of [ids].
  /// Ids of missing packs or objects are skipped, but stay stored, so they
  /// come back when the pack does.
  static List<ObjectEntry> resolve(
    Iterable<String> ids,
    Map<String, ObjectEntry> entries,
  ) => ids.map((id) => entries[id]).nonNulls.toList();

  /// The objects placed at least once, most placed first; ties keep the
  /// most recent first, then the id, so the order is always the same.
  List<String> frequent([int limit = kObjectRecentLimit]) {
    final ids =
        usage.entries.where((e) => e.value > 0).map((e) => e.key).toList()
          ..sort((a, b) {
            final byCount = usageOf(b).compareTo(usageOf(a));
            if (byCount != 0) return byCount;
            final byTime = (lastUsed[b] ?? 0).compareTo(lastUsed[a] ?? 0);
            if (byTime != 0) return byTime;
            return a.compareTo(b);
          });
    return ids.take(limit).toList();
  }

  /// Loads the history once; later calls return the loaded one. Broken
  /// stored values are ignored, so a bad entry never hides the rest.
  static Future<ObjectHistory> load() => _run(() async => changes.value);

  /// Remembers that [id] was placed. Saving errors are logged and the
  /// in-memory history still changes, so the session stays consistent.
  static Future<ObjectHistory> recordPlacement(String id, {DateTime? time}) =>
      _run(() async {
        final next = changes.value.placed(id, time ?? DateTime.now());
        changes.value = next;
        await _save(next, recent: true, usage: true);
        return next;
      });

  /// Empties the Recent section and the "Recently used" order. Usage counts
  /// stay.
  static Future<ObjectHistory> clearRecent() => _run(() async {
    final next = ObjectHistory(usage: changes.value.usage);
    changes.value = next;
    await _save(next, recent: true);
    return next;
  });

  /// Sets every usage count back to zero. The Recent section stays.
  static Future<ObjectHistory> resetUsage() => _run(() async {
    final current = changes.value;
    final next = ObjectHistory(
      recent: current.recent,
      lastUsed: current.lastUsed,
    );
    changes.value = next;
    await _save(next, usage: true);
    return next;
  });

  /// Moves the history of renamed objects (old id to new id) and drops
  /// that of [removed] ones, keeping the order.
  static Future<ObjectHistory> migrate({
    Map<String, String> renamed = const {},
    Set<String> removed = const {},
  }) => _run(() async {
    final current = changes.value;
    Map<String, int> move(Map<String, int> values) => {
      for (final MapEntry(:key, :value) in values.entries)
        if (!removed.contains(key)) renamed[key] ?? key: value,
    };
    final next = ObjectHistory(
      recent: <String>{
        for (final id in current.recent)
          if (!removed.contains(id)) renamed[id] ?? id,
      }.toList(),
      usage: move(current.usage),
      lastUsed: move(current.lastUsed),
    );
    changes.value = next;
    await _save(next, recent: true, usage: true);
    return next;
  });

  /// Drops the history of every object [test] accepts, such as the
  /// objects of a deleted pack.
  static Future<ObjectHistory> forget(bool Function(String id) test) =>
      _run(() async {
        final current = changes.value;
        final next = ObjectHistory(
          recent: current.recent.where((id) => !test(id)).toList(),
          usage: {
            for (final MapEntry(:key, :value) in current.usage.entries)
              if (!test(key)) key: value,
          },
          lastUsed: {
            for (final MapEntry(:key, :value) in current.lastUsed.entries)
              if (!test(key)) key: value,
          },
        );
        changes.value = next;
        await _save(next, recent: true, usage: true);
        return next;
      });

  /// Forgets the loaded history, for tests.
  @visibleForTesting
  static void resetForTest() {
    _loaded = false;
    _queue = null;
    changes.value = const ObjectHistory();
  }

  static Future<ObjectHistory> _run(Future<ObjectHistory> Function() action) {
    Future<ObjectHistory> step() async {
      if (!_loaded) {
        changes.value = await _read();
        _loaded = true;
      }
      return action();
    }

    final previous = _queue;
    final result = previous == null ? step() : previous.then((_) => step());
    // A failed step must not stop the next one.
    late final Future<void> done;
    done = result
        .then<void>(
          (_) {},
          onError: (Object e) {
            debugPrint('Object history: $e');
          },
        )
        .whenComplete(() {
          if (identical(_queue, done)) _queue = null;
        });
    _queue = done;
    return result;
  }

  static Future<ObjectHistory> _read() async {
    final prefs = await SharedPreferences.getInstance();
    List<String> recent;
    try {
      recent = prefs.getStringList(kObjectRecentKey) ?? const [];
    } catch (_) {
      recent = const [];
    }
    return ObjectHistory(
      recent: recent.toSet().take(kObjectRecentLimit).toList(),
      usage: _readCounts(prefs, kObjectUsageKey),
      lastUsed: _readCounts(prefs, kObjectLastUsedKey),
    );
  }

  /// A stored JSON map of ids to non-negative whole numbers. Anything else
  /// is dropped.
  static Map<String, int> _readCounts(SharedPreferences prefs, String key) {
    try {
      final raw = prefs.getString(key);
      if (raw == null) return const {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const {};
      return {
        for (final MapEntry(:key, :value) in decoded.entries)
          if (key is String && value is int && value >= 0) key: value,
      };
    } catch (_) {
      return const {};
    }
  }

  static Future<void> _save(
    ObjectHistory history, {
    bool recent = false,
    bool usage = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final results = await [
      if (recent) ...[
        prefs.setStringList(kObjectRecentKey, history.recent),
        prefs.setString(kObjectLastUsedKey, jsonEncode(history.lastUsed)),
      ],
      if (usage) prefs.setString(kObjectUsageKey, jsonEncode(history.usage)),
    ].wait;
    if (results.contains(false)) {
      debugPrint('Object history: could not save');
    }
  }
}
