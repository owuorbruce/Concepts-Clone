import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Reduce effects": when on, glass panels are drawn opaque instead of
/// blurred. The user can turn it on or off in Appearance. Until they do, a
/// slow start reduces effects for that session, and only
/// [slowStartsToKeep] slow starts in a row keep them reduced.
abstract final class LwEffects {
  static const _key = 'linewild.reduceEffects';
  static const _autoKey = 'linewild.reduceEffects.auto';
  static const _slowStartsKey = 'linewild.reduceEffects.slowStarts';

  /// Slow starts in a row after which effects stay reduced.
  static const slowStartsToKeep = 3;

  /// Frames after start that are not measured: the first frames compile
  /// shaders and load fonts, and are slow on every device.
  static const warmUpFrames = 60;

  /// Whether glass is replaced by opaque surfaces.
  static final reduce = ValueNotifier<bool>(false);

  /// Whether [reduce] was turned on by the frame budget check.
  static final automatic = ValueNotifier<bool>(false);

  /// Whether the user chose on or off in Appearance.
  static bool _chosen = false;

  static bool _checking = false;

  /// Loads the stored choice. Safe to call more than once.
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _chosen = prefs.containsKey(_key);
    automatic.value = !_chosen && (prefs.getBool(_autoKey) ?? false);
    reduce.value = prefs.getBool(_key) ?? automatic.value;
  }

  /// Sets the user's choice; it overrides the automatic one for good.
  static Future<void> set(bool value) async {
    reduce.value = value;
    automatic.value = false;
    _chosen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
    await prefs.setBool(_autoKey, false);
  }

  /// After [warmUpFrames], watches [sampleFrames] frames; if more than a
  /// quarter take longer than 1.5 frame budgets, this start was slow and
  /// effects are reduced for this session ([onReduced] is called so the
  /// user can be told). It does nothing once the user chose in Appearance.
  static void startFrameBudgetCheck({
    int sampleFrames = 120,
    VoidCallback? onReduced,
  }) {
    if (_checking || reduce.value || _chosen) return;
    _checking = true;
    var skipped = 0;
    final timings = <FrameTiming>[];
    late final TimingsCallback callback;
    callback = (frames) {
      for (final frame in frames) {
        if (skipped < warmUpFrames) {
          skipped++;
        } else {
          timings.add(frame);
        }
      }
      if (timings.length < sampleFrames) return;
      SchedulerBinding.instance.removeTimingsCallback(callback);
      _checking = false;
      recordStart(slow: isSlow(timings), onReduced: onReduced);
    };
    SchedulerBinding.instance.addTimingsCallback(callback);
  }

  /// Whether more than a quarter of [timings] took over 1.5 frame budgets.
  @visibleForTesting
  static bool isSlow(List<FrameTiming> timings) {
    const budget = Duration(microseconds: 16667 * 3 ~/ 2);
    final slow = timings.where((t) => t.totalSpan > budget).length;
    return slow * 4 > timings.length;
  }

  /// Records whether this start was [slow]. A slow start reduces effects
  /// for this session; [slowStartsToKeep] in a row keep them reduced. A
  /// smooth start counts again from zero.
  @visibleForTesting
  static Future<void> recordStart({
    required bool slow,
    VoidCallback? onReduced,
  }) async {
    if (_chosen) return;
    final prefs = await SharedPreferences.getInstance();
    if (!slow) {
      await prefs.remove(_slowStartsKey);
      return;
    }
    final starts = (prefs.getInt(_slowStartsKey) ?? 0) + 1;
    await prefs.setInt(_slowStartsKey, starts);
    if (starts >= slowStartsToKeep) await prefs.setBool(_autoKey, true);
    if (_chosen) return;
    reduce.value = true;
    automatic.value = true;
    onReduced?.call();
  }

  /// Forgets the session state, for tests.
  @visibleForTesting
  static void resetForTest() {
    reduce.value = false;
    automatic.value = false;
    _chosen = false;
    _checking = false;
  }
}
