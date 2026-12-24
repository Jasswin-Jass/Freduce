import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/error_handler.dart';
import '../../core/utils/validators.dart';
import '../../models/meal.dart';
import '../../models/waste_log.dart';
import '../../providers/dashboard_provider.dart';
import '../../providers/meal_provider.dart';
import '../../widgets/error_view.dart';
import '../../widgets/loading_view.dart';

class WasteEntryScreen extends ConsumerStatefulWidget {
  final int mealId;

  const WasteEntryScreen({super.key, required this.mealId});

  @override
  ConsumerState<WasteEntryScreen> createState() => _WasteEntryScreenState();
}

class _WasteEntryScreenState extends ConsumerState<WasteEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _preparedController = TextEditingController();
  final _servedController = TextEditingController();
  final _wastedController = TextEditingController();
  final _attendanceController = TextEditingController();
  final _notesController = TextEditingController();

  // Dish-level waste tracking controllers keyed by meal_item_id
  final Map<int, TextEditingController> _dishPrepCtrls = {};
  final Map<int, TextEditingController> _dishServCtrls = {};
  final Map<int, TextEditingController> _dishWastCtrls = {};

  bool _isEditing = false;
  int? _existingWasteLogId;
  String? _validationError;

  @override
  void dispose() {
    _preparedController.dispose();
    _servedController.dispose();
    _wastedController.dispose();
    _attendanceController.dispose();
    _notesController.dispose();
    for (final c in _dishPrepCtrls.values) {
      c.dispose();
    }
    for (final c in _dishServCtrls.values) {
      c.dispose();
    }
    for (final c in _dishWastCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _ensureDishControllers(Meal? meal, WasteLog? existingLog) {
    if (meal == null) return;
    final existingMap = {
      for (final item in existingLog?.items ?? const <WasteLogItem>[])
        item.mealItemId: item,
    };
    for (final mi in meal.mealItems) {
      if (!_dishPrepCtrls.containsKey(mi.id)) {
        final ex = existingMap[mi.id];
        _dishPrepCtrls[mi.id] = TextEditingController(
          text: ex != null ? ex.preparedPortions.toStringAsFixed(0) : '',
        );
        _dishServCtrls[mi.id] = TextEditingController(
          text: ex != null ? ex.servedPortions.toStringAsFixed(0) : '',
        );
        _dishWastCtrls[mi.id] = TextEditingController(
          text: ex != null ? ex.wastedPortions.toStringAsFixed(0) : '',
        );
      }
    }
  }

  List<WasteLogItem> _collectDishItems(Meal? meal) {
    if (meal == null) return const [];
    final out = <WasteLogItem>[];
    for (final mi in meal.mealItems) {
      final p = double.tryParse(_dishPrepCtrls[mi.id]?.text.trim() ?? '');
      final s = double.tryParse(_dishServCtrls[mi.id]?.text.trim() ?? '');
      final w = double.tryParse(_dishWastCtrls[mi.id]?.text.trim() ?? '');
      if (p != null || s != null || w != null) {
        out.add(
          WasteLogItem(
            mealItemId: mi.id,
            foodItemId: mi.foodItemId,
            foodName: mi.foodItem?.name ?? 'Dish',
            portionGrams: mi.portionGrams,
            preparedPortions: p ?? 0.0,
            servedPortions: s ?? 0.0,
            wastedPortions: w ?? 0.0,
          ),
        );
      }
    }
    return out;
  }

  void _autoSumFromDishes(Meal? meal) {
    final items = _collectDishItems(meal);
    if (items.isEmpty) return;
    final p = items.fold<double>(0, (sum, i) => sum + i.preparedPortions);
    final s = items.fold<double>(0, (sum, i) => sum + i.servedPortions);
    final w = items.fold<double>(0, (sum, i) => sum + i.wastedPortions);
    _preparedController.text = p.toStringAsFixed(0);
    _servedController.text = s.toStringAsFixed(0);
    _wastedController.text = w.toStringAsFixed(0);
  }

  void _populateForm(WasteLog log) {
    _existingWasteLogId = log.id;
    _preparedController.text = log.preparedPortions % 1 == 0
        ? log.preparedPortions.toInt().toString()
        : log.preparedPortions.toString();
    _servedController.text = log.servedPortions % 1 == 0
        ? log.servedPortions.toInt().toString()
        : log.servedPortions.toString();
    _wastedController.text = log.wastedPortions % 1 == 0
        ? log.wastedPortions.toInt().toString()
        : log.wastedPortions.toString();
    _attendanceController.text = log.actualAttendanceCount?.toString() ?? '';
    _notesController.text = log.notes ?? '';
  }

  Future<void> _handleSaveWaste(Meal? meal) async {
    if (!_formKey.currentState!.validate()) return;

    final dishItems = _collectDishItems(meal);
    for (final d in dishItems) {
      final dErr = Validators.validateWastePortions(
        prepared: d.preparedPortions,
        served: d.servedPortions,
        wasted: d.wastedPortions,
      );
      if (dErr != null) {
        setState(() => _validationError = '${d.foodName}: $dErr');
        return;
      }
    }

    final prepared = double.tryParse(_preparedController.text.trim()) ?? 0.0;
    final served = double.tryParse(_servedController.text.trim()) ?? 0.0;
    final wasted = double.tryParse(_wastedController.text.trim()) ?? 0.0;
    final attendanceText = _attendanceController.text.trim();
    final attendance =
        attendanceText.isNotEmpty ? int.tryParse(attendanceText) : null;

    // Validate portion relationships & non-negative constraints
    final portionError = Validators.validateWastePortions(
      prepared: prepared,
      served: served,
      wasted: wasted,
      attendance: attendance,
    );
    if (portionError != null) {
      setState(() {
        _validationError = portionError;
      });
      return;
    }

    setState(() {
      _validationError = null;
    });

    try {
      if (_existingWasteLogId != null) {
        await ref.read(wasteLogNotifierProvider.notifier).updateWasteLog(
              mealId: widget.mealId,
              wasteLogId: _existingWasteLogId!,
              preparedPortions: prepared,
              servedPortions: served,
              wastedPortions: wasted,
              actualAttendanceCount: attendance,
              notes: _notesController.text.trim().isNotEmpty
                  ? _notesController.text.trim()
                  : null,
              items: dishItems,
            );
      } else {
        await ref.read(wasteLogNotifierProvider.notifier).createWasteLog(
              mealId: widget.mealId,
              preparedPortions: prepared,
              servedPortions: served,
              wastedPortions: wasted,
              actualAttendanceCount: attendance,
              notes: _notesController.text.trim().isNotEmpty
                  ? _notesController.text.trim()
                  : null,
              items: dishItems,
            );
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle_rounded, color: Colors.white),
                SizedBox(width: 8),
                Text('Waste record saved successfully'),
              ],
            ),
            backgroundColor: AppTheme.forestGreen,
          ),
        );
        context.pop();
      }
    } catch (e) {
      setState(() {
        _validationError = ErrorHandler.getFriendlyErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mealAsync = ref.watch(mealDetailProvider(widget.mealId));
    final existingLogAsync = ref.watch(mealWasteLogProvider(widget.mealId));
    final predictionAsync = ref.watch(foodPredictionProvider(widget.mealId));
    final submitState = ref.watch(wasteLogNotifierProvider);
    final isSubmitting = submitState.isLoading;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Record Meal Waste'),
      ),
      body: mealAsync.when(
        data: (meal) {
          return existingLogAsync.when(
            data: (existingLog) {
              final hasExisting = existingLog != null;

              // If record exists and we're not actively in edit mode, show the summary view
              if (hasExisting && !_isEditing) {
                return _buildExistingRecordView(meal, existingLog);
              }

              // Otherwise show the entry/edit form
              _ensureDishControllers(meal, existingLog);
              return _buildWasteForm(meal, predictionAsync, isSubmitting, hasExisting);
            },
            loading: () => const Center(
              child: LoadingView(message: 'Checking existing waste records...'),
            ),
            error: (err, _) => ErrorView(
              message: ErrorHandler.getFriendlyErrorMessage(err),
              onRetry: () => ref.invalidate(mealWasteLogProvider(widget.mealId)),
            ),
          );
        },
        loading: () => const Center(
          child: LoadingView(message: 'Loading meal info...'),
        ),
        error: (err, _) => ErrorView(
          message: ErrorHandler.getFriendlyErrorMessage(err),
          onRetry: () => ref.invalidate(mealDetailProvider(widget.mealId)),
        ),
      ),
    );
  }

  Widget _buildExistingRecordView(Meal? meal, WasteLog existingLog) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Meal Info Card
          Card(
            color: Colors.white,
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.softSage,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      meal?.iconData ?? Icons.restaurant_rounded,
                      size: 26,
                      color: AppTheme.forestGreen,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          meal?.displayName ?? 'Meal',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.inkPrimary,
                          ),
                        ),
                        if (meal != null && meal.menuName.isNotEmpty)
                          Text(
                            meal.menuName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: AppTheme.inkSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Already Recorded Card
          Card(
            color: const Color(0xFFF0FDF4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFF86EFAC)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFF15803D),
                        size: 24,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Meal Result Already Recorded',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF166534),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildRecordRow('Prepared Portions', '${existingLog.preparedPortions}'),
                  _buildRecordRow('Served Portions', '${existingLog.servedPortions}'),
                  _buildRecordRow('Wasted Portions', '${existingLog.wastedPortions}'),
                  if (existingLog.actualAttendanceCount != null)
                    _buildRecordRow(
                      'Actual Attendance',
                      '${existingLog.actualAttendanceCount} students',
                    ),
                  if (existingLog.notes != null && existingLog.notes!.isNotEmpty) ...[
                    const Divider(height: 24),
                    const Text(
                      'Notes:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF334155),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      existingLog.notes!,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          FilledButton.icon(
            onPressed: () {
              _populateForm(existingLog);
              setState(() {
                _isEditing = true;
                _validationError = null;
              });
            },
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: const Text('Edit Record'),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 14, color: Color(0xFF334155)),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWasteForm(
    Meal? meal,
    AsyncValue<dynamic> predictionAsync,
    bool isSubmitting,
    bool hasExisting,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Meal Header
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.softSage,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        meal?.iconData ?? Icons.restaurant_rounded,
                        size: 26,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            meal?.displayName ?? 'Meal',
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.inkPrimary,
                            ),
                          ),
                          if (meal != null && meal.menuName.isNotEmpty)
                            Text(
                              meal.menuName,
                              style: const TextStyle(
                                fontSize: 14.5,
                                color: AppTheme.inkSecondary,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Optional Preparation Recommendation Reference
            predictionAsync.when(
              data: (predictions) {
                if (predictions.isEmpty) return const SizedBox.shrink();
                return Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFBFDBFE)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.lightbulb_outline_rounded,
                            size: 18,
                            color: Color(0xFF1D4ED8),
                          ),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Suggested Cooking Amounts (Reference)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E40AF),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ...predictions.map((p) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.0),
                            child: Text(
                              '• ${p.foodName}: ${p.recommendedPortions} portions (${p.formattedQuantity})',
                              style: const TextStyle(
                                fontSize: 14,
                                color: Color(0xFF1E3A8A),
                              ),
                            ),
                          )),
                    ],
                  ),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (e, s) => const SizedBox.shrink(),
            ),

            if (_validationError != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Color(0xFFDC2626),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: const TextStyle(
                          color: Color(0xFFB91C1C),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Prepared Portions
            TextFormField(
              controller: _preparedController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d*')),
              ],
              decoration: const InputDecoration(
                labelText: 'Prepared Portions *',
                hintText: 'e.g. 100',
                prefixIcon: Icon(Icons.soup_kitchen_outlined),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter prepared portions';
                }
                final val = double.tryParse(v.trim());
                if (val == null || val < 0) {
                  return 'Prepared portions must be 0 or greater';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Served Portions
            TextFormField(
              controller: _servedController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d*')),
              ],
              decoration: const InputDecoration(
                labelText: 'Served Portions *',
                hintText: 'e.g. 92',
                prefixIcon: Icon(Icons.restaurant_rounded),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter served portions';
                }
                final val = double.tryParse(v.trim());
                if (val == null || val < 0) {
                  return 'Served portions must be 0 or greater';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Wasted Portions
            TextFormField(
              controller: _wastedController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d*')),
              ],
              decoration: const InputDecoration(
                labelText: 'Wasted Portions *',
                hintText: 'e.g. 8',
                prefixIcon: Icon(Icons.delete_outline_rounded),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) {
                  return 'Enter wasted portions';
                }
                final val = double.tryParse(v.trim());
                if (val == null || val < 0) {
                  return 'Wasted portions must be 0 or greater';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Actual Attendance (Integer)
            TextFormField(
              controller: _attendanceController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
              ],
              decoration: const InputDecoration(
                labelText: 'Actual Attendance (Students)',
                hintText: 'e.g. 90',
                prefixIcon: Icon(Icons.people_alt_outlined),
              ),
              validator: (v) {
                if (v != null && v.trim().isNotEmpty) {
                  final val = int.tryParse(v.trim());
                  if (val == null || val < 0) {
                    return 'Attendance must be 0 or greater';
                  }
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Notes
            TextFormField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes (Optional)',
                hintText: 'Add remarks about meal turnout or waste reasons...',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 24),

            // Dish-level Waste & Consumption Breakdown
            if (meal != null && meal.mealItems.isNotEmpty) ...[
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Dish-Level Breakdown (Optional)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => setState(() => _autoSumFromDishes(meal)),
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('Add to Totals'),
                  ),
                ],
              ),
              ...meal.mealItems.map((mi) => Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${mi.foodItem?.name ?? "Dish"} (${mi.portionGrams}g/portion)',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _dishPrepCtrls[mi.id],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Prep',
                                    isDense: true,
                                    contentPadding: EdgeInsets.all(10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: TextField(
                                  controller: _dishServCtrls[mi.id],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Served',
                                    isDense: true,
                                    contentPadding: EdgeInsets.all(10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: TextField(
                                  controller: _dishWastCtrls[mi.id],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Wasted',
                                    isDense: true,
                                    contentPadding: EdgeInsets.all(10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
              const SizedBox(height: 10),
            ],

            // Action Buttons
            Row(
              children: [
                if (hasExisting) ...[
                  OutlinedButton(
                    onPressed: isSubmitting
                        ? null
                        : () {
                            setState(() {
                              _isEditing = false;
                              _validationError = null;
                            });
                          },
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: FilledButton.icon(
                    onPressed: isSubmitting
                        ? null
                        : () => _handleSaveWaste(meal),
                    icon: isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded, size: 18),
                    label: Text(
                      isSubmitting
                          ? 'Saving...'
                          : hasExisting
                              ? 'Update Waste Record'
                              : 'Save Waste Record',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
