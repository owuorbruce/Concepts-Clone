import 'package:butterfly/src/generated/i18n/app_localizations.dart';
import 'package:butterfly/theme/components/components.dart';
import 'package:butterfly_api/butterfly_api.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../floor_plan/floor_plan.dart';
import '../style.dart';
import 'object_library.dart' show ObjectPreview;
import 'object_library_settings.dart';
import 'object_placement.dart';
import 'object_store.dart';

/// Millimeters per inch, exactly.
const kMillimetersPerInch = 25.4;

/// What an object is, from its metadata (never from its name).
enum ObjectKind { furniture, wall, door, window, artwork, picture, component }

/// The facts an object's metadata states. Sizes are in inches, as the packs
/// store them; a size is null unless the metadata gives it.
@immutable
class ObjectFacts {
  const ObjectFacts({
    required this.kind,
    required this.staysPicture,
    this.widthIn,
    this.depthIn,
    this.heightIn,
    this.thicknessIn,
    this.material,
  });

  final ObjectKind kind;

  /// Whether placing keeps a picture (see [objectStaysPicture]).
  final bool staysPicture;
  final double? widthIn, depthIn, heightIn, thicknessIn;
  final String? material;

  static final _cache = Expando<ObjectFacts>('objectFacts');

  /// The facts of [component]: `furnishing` for furniture, `amaze.wall`
  /// and `amaze.opening` for walls, doors and windows. Remembered per
  /// component.
  static ObjectFacts of(ButterflyComponent component) =>
      _cache[component] ??= _read(component);

  static ObjectFacts _read(ButterflyComponent component) {
    final staysPicture = objectStaysPicture(component);
    Map? tag(String key) => component.elements
        .map((e) => e.extra[key])
        .whereType<Map>()
        .firstOrNull;
    double? size(Map? map, String key) {
      final value = map?[key];
      return value is num && value.isFinite && value > 0
          ? value.toDouble()
          : null;
    }

    final wall = tag(kWallExtraKey);
    if (wall != null) {
      return ObjectFacts(
        kind: ObjectKind.wall,
        staysPicture: false,
        thicknessIn: size(wall, 'thicknessIn'),
      );
    }
    final opening = openingOf(component);
    if (opening != null) {
      final kind = switch (opening.kind) {
        'door' => ObjectKind.door,
        'window' => ObjectKind.window,
        _ => null,
      };
      if (kind != null) {
        return ObjectFacts(
          kind: kind,
          staysPicture: staysPicture,
          widthIn: opening.widthIn,
        );
      }
    }
    final furnishing = tag('furnishing');
    if (furnishing != null) {
      final material = furnishing['material'];
      return ObjectFacts(
        kind: ObjectKind.furniture,
        staysPicture: staysPicture,
        widthIn: size(furnishing, 'widthIn'),
        depthIn: size(furnishing, 'depthIn'),
        heightIn: size(furnishing, 'heightIn'),
        material: material is String && material.trim().isNotEmpty
            ? material.trim()
            : null,
      );
    }
    final elements = component.elements;
    final ObjectKind kind;
    if (staysPicture) {
      kind = ObjectKind.picture;
    } else if (elements.isNotEmpty &&
        elements.every((e) => e is SvgElement || e is PenElement)) {
      kind = ObjectKind.artwork;
    } else {
      kind = ObjectKind.component;
    }
    return ObjectFacts(kind: kind, staysPicture: staysPicture);
  }
}

String objectKindLabel(ObjectKind kind, AppLocalizations loc) => switch (kind) {
  .furniture => loc.amazeObjectKindFurniture,
  .wall => loc.amazeObjectKindWall,
  .door => loc.amazeObjectKindDoor,
  .window => loc.amazeObjectKindWindow,
  .artwork => loc.amazeObjectKindArtwork,
  .picture => loc.amazeObjectKindPicture,
  .component => loc.amazeObjectKindComponent,
};

String objectUnitLabel(ObjectLengthUnit unit, AppLocalizations loc) =>
    switch (unit) {
      .millimeters => loc.amazeObjectUnitMillimeters,
      .centimeters => loc.amazeObjectUnitCentimeters,
      .meters => loc.amazeObjectUnitMeters,
      .inches => loc.amazeObjectUnitInches,
      .feetInches => loc.amazeObjectUnitFeetInches,
    };

/// [inches] in [unit], rounded once from the stored value, so showing a
/// size never changes it and rounding never adds up.
///
/// 1 in = 25.4 mm and 1 ft = 12 in. Millimeters are whole, centimeters
/// have one decimal, meters three and inches one.
String formatObjectLength(
  double inches,
  ObjectLengthUnit unit,
  AppLocalizations loc,
) {
  final locale = Intl.verifiedLocale(
    loc.localeName,
    NumberFormat.localeExists,
    onFailure: (_) => 'en',
  );
  String number(double value, int digits) {
    final format = NumberFormat.decimalPattern(locale)
      ..minimumFractionDigits = 0
      ..maximumFractionDigits = digits;
    return format.format(value);
  }

  switch (unit) {
    case .millimeters:
      return loc.amazeLengthMillimeters(
        number(inches * kMillimetersPerInch, 0),
      );
    case .centimeters:
      return loc.amazeLengthCentimeters(
        number(inches * kMillimetersPerInch / 10, 1),
      );
    case .meters:
      return loc.amazeLengthMeters(
        number(inches * kMillimetersPerInch / 1000, 3),
      );
    case .inches:
      return loc.amazeLengthInches(number(inches, 1));
    case .feetInches:
      // Round to a tenth of an inch first, so 11.96 in becomes 1 ft 0 in,
      // not 0 ft 12 in.
      final tenths = (inches * 10).round();
      final feet = tenths ~/ 120;
      final rest = (tenths - feet * 120) / 10;
      if (feet == 0) return loc.amazeLengthInches(number(rest, 1));
      return loc.amazeLengthFeetInches(
        number(feet.toDouble(), 0),
        number(rest, 1),
      );
  }
}

/// Screens at least this wide show the object info as a dialog, smaller
/// ones as a bottom sheet.
const kObjectInfoDialogBreakpoint = 600.0;

/// Shows the details of [entry]: as a dialog on tablets and desktops, as a
/// bottom sheet on small screens. Nothing in it changes the drawing.
///
/// [onToggleFavorite] stars or unstars the object and returns whether it
/// is a favorite afterwards.
Future<void> showObjectInfo(
  BuildContext context, {
  required ObjectEntry entry,
  required bool editable,
  required bool favorite,
  required ObjectLengthUnit unit,
  required Future<bool> Function() onToggleFavorite,
  VoidCallback? onShowPack,
  VoidCallback? onPlace,
  List<ObjectInfoAction> actions = const [],
}) {
  final view = ObjectInfoView(
    entry: entry,
    editable: editable,
    favorite: favorite,
    unit: unit,
    onToggleFavorite: onToggleFavorite,
    onShowPack: onShowPack,
    onPlace: onPlace,
    actions: actions,
  );
  if (MediaQuery.sizeOf(context).width >= kObjectInfoDialogBreakpoint) {
    return showLwDialog(
      context: context,
      builder: (context) => LwDialog(
        key: const ValueKey('amaze-object-info-dialog'),
        title: entry.name,
        width: 520,
        onClose: () => Navigator.of(context).pop(),
        content: view,
      ),
    );
  }
  return showLwSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        key: const ValueKey('amaze-object-info-sheet'),
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(entry.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            view,
          ],
        ),
      ),
    ),
  );
}

/// An action on a saved object, shown in its info. The info closes
/// before [onPressed] runs.
@immutable
class ObjectInfoAction {
  const ObjectInfoAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  /// Names the action in keys: `('amaze-object-info-action', id)`.
  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
}

/// The preview and the facts of one object.
class ObjectInfoView extends StatefulWidget {
  const ObjectInfoView({
    super.key,
    required this.entry,
    required this.editable,
    required this.favorite,
    required this.unit,
    required this.onToggleFavorite,
    this.onShowPack,
    this.onPlace,
    this.actions = const [],
  });

  final ObjectEntry entry;
  final bool editable, favorite;
  final ObjectLengthUnit unit;
  final Future<bool> Function() onToggleFavorite;
  final VoidCallback? onShowPack;

  /// Places the object; the info closes first.
  final VoidCallback? onPlace;

  /// Changes to a saved object of the user's own pack, in a menu.
  final List<ObjectInfoAction> actions;

  @override
  State<ObjectInfoView> createState() => _ObjectInfoViewState();
}

class _ObjectInfoViewState extends State<ObjectInfoView> {
  late bool _favorite = widget.favorite;
  bool _busy = false;

  Future<void> _toggleFavorite() async {
    setState(() => _busy = true);
    try {
      final favorite = await widget.onToggleFavorite();
      if (mounted) setState(() => _favorite = favorite);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Closes the info, then runs [action].
  void _closeThen(VoidCallback action) {
    Navigator.of(context).maybePop();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final entry = widget.entry;
    final facts = ObjectFacts.of(entry.component);
    String length(double inches) =>
        formatObjectLength(inches, widget.unit, loc);
    final editing = !widget.editable
        ? loc.amazeObjectReadOnly
        : switch (facts.kind) {
            .wall => loc.amazeObjectEditableWall,
            .door || .window => null,
            _ when facts.staysPicture => loc.amazeObjectStaysPicture,
            _
                when entry.component.elements.any(
                  (element) => element is SvgElement,
                ) =>
              loc.amazeObjectEditableStrokes,
            _ => loc.amazeObjectEditableElements,
          };
    final rows = <(String, String, String)>[
      (loc.type, objectKindLabel(facts.kind, loc), 'type'),
      if (entry.category case final category?)
        (loc.amazeObjectInfoCategory, category, 'category'),
      (loc.pack, entry.packName, 'pack'),
      if (facts.widthIn case final width?) (loc.width, length(width), 'width'),
      if (facts.depthIn case final depth?)
        (loc.amazeObjectInfoDepth, length(depth), 'depth'),
      if (facts.heightIn case final height?)
        (loc.height, length(height), 'height'),
      if (facts.thicknessIn case final thickness?)
        (loc.amazeObjectInfoThickness, length(thickness), 'thickness'),
      if (facts.material case final material?)
        (loc.amazeObjectInfoMaterial, material, 'material'),
      if (editing != null) (loc.amazeObjectInfoEditing, editing, 'editing'),
      if (facts.kind == .door || facts.kind == .window)
        (loc.amazeObjectInfoPlacement, loc.amazeTapWallToPlace, 'placement'),
      (
        loc.amazeObjectInfoFavorite,
        _favorite ? loc.amazeObjectIsFavorite : loc.amazeObjectIsNotFavorite,
        'favorite',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ObjectPreviewViewer(component: entry.component),
        const SizedBox(height: 16),
        for (final (label, value, key) in rows)
          _FactRow(
            key: ValueKey(('amaze-object-info', key)),
            label: label,
            value: value,
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (widget.onPlace case final onPlace? when widget.editable)
              LwButton.primary(
                key: const ValueKey('amaze-object-info-place'),
                label: loc.amazeObjectPlace,
                icon: const PhosphorIcon(PhosphorIconsLight.plus, size: 18),
                onPressed: () => _closeThen(onPlace),
              ),
            LwButton(
              key: const ValueKey('amaze-object-info-favorite'),
              label: _favorite
                  ? loc.amazeObjectRemoveFavorite
                  : loc.amazeObjectAddFavorite,
              icon: PhosphorIcon(
                _favorite ? PhosphorIconsFill.star : PhosphorIconsLight.star,
                size: 18,
              ),
              onPressed: _busy ? null : _toggleFavorite,
            ),
            if (widget.onShowPack case final onShowPack?)
              LwButton.quiet(
                key: const ValueKey('amaze-object-info-pack'),
                label: loc.amazeObjectPackInfo,
                onPressed: onShowPack,
              ),
            if (widget.actions.isNotEmpty)
              MenuAnchor(
                menuChildren: [
                  for (final action in widget.actions)
                    MenuItemButton(
                      key: ValueKey(('amaze-object-info-action', action.id)),
                      leadingIcon: PhosphorIcon(action.icon),
                      onPressed: () => _closeThen(action.onPressed),
                      child: Text(action.label),
                    ),
                ],
                builder: (context, controller, _) => IconButton(
                  key: const ValueKey('amaze-object-info-more'),
                  tooltip: loc.amazeObjectMoreActions,
                  icon: const PhosphorIcon(
                    PhosphorIconsLight.dotsThreeVertical,
                  ),
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _FactRow extends StatelessWidget {
  const _FactRow({super.key, required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final style = AmazeStyle.linewild(context);
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                label,
                style: textTheme.bodySmall?.copyWith(color: style.muted),
              ),
            ),
            Expanded(
              child: SelectableText(
                value,
                style: textTheme.bodyMedium?.copyWith(color: style.onSurface),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An enlarged [ObjectPreview] that can be zoomed and panned, on a light
/// or dark background. Only the view moves; the object is not changed.
class ObjectPreviewViewer extends StatefulWidget {
  const ObjectPreviewViewer({super.key, required this.component});

  final ButterflyComponent component;

  @override
  State<ObjectPreviewViewer> createState() => _ObjectPreviewViewerState();
}

class _ObjectPreviewViewerState extends State<ObjectPreviewViewer> {
  final _transform = TransformationController();
  bool _dark = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context);
    final style = AmazeStyle.linewild(context);
    final background = _dark
        ? const Color(0xFF1C1E1B)
        : const Color(0xFFFAFAF7);
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        key: ValueKey(('amaze-object-info-preview', _dark)),
        color: background,
        child: SizedBox(
          height: 240,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  transformationController: _transform,
                  minScale: 1,
                  maxScale: 8,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ObjectPreview(component: widget.component),
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: Material(
                  color: style.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: const ValueKey('amaze-object-info-background'),
                        tooltip: loc.amazeObjectPreviewBackground,
                        isSelected: _dark,
                        onPressed: () => setState(() => _dark = !_dark),
                        icon: PhosphorIcon(
                          PhosphorIconsLight.circleHalf,
                          color: style.onSurface,
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('amaze-object-info-reset'),
                        tooltip: loc.amazeObjectPreviewReset,
                        onPressed: () => _transform.value = Matrix4.identity(),
                        icon: PhosphorIcon(
                          PhosphorIconsLight.arrowsIn,
                          color: style.onSurface,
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

/// Shows what the metadata of [pack] says about it. The pack's author text
/// is shown as written; license and source only come from the separate
/// fields of the objects (see [ObjectPackOrigin]), never from that text.
Future<void> showObjectPackInfo(BuildContext context, ObjectPack pack) {
  final loc = AppLocalizations.of(context);
  final origin = pack.origin;
  final rows = <(String, String, String)>[
    if (pack.description.isNotEmpty)
      (loc.description, pack.description, 'description'),
    if (origin != null && origin.author.isNotEmpty)
      (loc.author, origin.author, 'author')
    else if (pack.author.isNotEmpty)
      (loc.amazeObjectPackCredits, pack.author, 'credits'),
    if (pack.version.isNotEmpty) (loc.version, pack.version, 'version'),
    if (origin != null && origin.license.isNotEmpty)
      (
        loc.license,
        [
          origin.license,
          if (origin.licenseUrl.isNotEmpty) origin.licenseUrl,
        ].join('\n'),
        'license',
      ),
    if (origin != null && origin.url.isNotEmpty)
      (loc.source, origin.url, 'source'),
    (loc.amazeObjectPackObjects, '${pack.objects.length}', 'objects'),
    (loc.amazeObjectPackCategories, '${pack.categories.length}', 'categories'),
    (
      loc.type,
      pack.source == .bundled
          ? loc.amazeObjectBundledPacks
          : loc.amazeObjectInstalledPacks,
      'kind',
    ),
  ];
  return showLwDialog(
    context: context,
    builder: (context) => LwDialog(
      key: const ValueKey('amaze-object-pack-info'),
      title: pack.name,
      onClose: () => Navigator.of(context).pop(),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (label, value, key) in rows)
            _FactRow(
              key: ValueKey(('amaze-object-pack-info', key)),
              label: label,
              value: value,
            ),
        ],
      ),
    ),
  );
}
