import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../models/food_prediction.dart';

class FoodPredictionCard extends StatefulWidget {
  final FoodPrediction prediction;

  const FoodPredictionCard({
    super.key,
    required this.prediction,
  });

  @override
  State<FoodPredictionCard> createState() => _FoodPredictionCardState();
}

class _FoodPredictionCardState extends State<FoodPredictionCard> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.prediction;
    final hasHistory = p.hasHistoricalData;
    final noShowPercent = (p.historicalNoShowRate * 100).toStringAsFixed(1);
    final confidencePct = (p.confidenceScore * 100).round();

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Food name and serving portion
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    p.foodName,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.inkPrimary,
                    ),
                  ),
                ),
                if (p.portionGrams > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.warmCream,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE4E0D5)),
                    ),
                    child: Text(
                      '${p.portionGrams.toInt()} g',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),

            // Mode badge + confidence
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: p.isMlPrediction
                        ? AppTheme.softSage
                        : AppTheme.amberSoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        p.isMlPrediction
                            ? Icons.auto_awesome_rounded
                            : Icons.rule_rounded,
                        size: 15,
                        color: p.isMlPrediction
                            ? AppTheme.forestGreen
                            : const Color(0xFF92400E),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        p.isMlPrediction
                            ? 'ML Forecast · $confidencePct% confident'
                            : 'Simple Estimate',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: p.isMlPrediction
                              ? AppTheme.forestGreen
                              : const Color(0xFF92400E),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Demand Context
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.people_outline_rounded,
                            size: 15,
                            color: AppTheme.inkSecondary,
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Students requesting this',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.inkSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p.confirmedWantCount}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(
                            Icons.trending_up_rounded,
                            size: 15,
                            color: AppTheme.inkSecondary,
                          ),
                          SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Expected demand (p50)',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.inkSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${p.expectedDemand.toStringAsFixed(1)} portions',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Highlighted Recommendation Box
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.softSage,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppTheme.sageGreen.withValues(alpha: 0.65),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.forestGreen,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.soup_kitchen_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'RECOMMENDED TO COOK',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.5,
                            color: AppTheme.forestGreen,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${p.recommendedPortions} portions',
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: AppTheme.forestDark,
                              ),
                            ),
                            Text(
                              'about ${p.formattedQuantity}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.forestGreen,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Historical Adjustment Note
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: hasHistory ? AppTheme.amberSoft : AppTheme.warmCream,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(
                      hasHistory
                          ? Icons.history_rounded
                          : Icons.info_outline_rounded,
                      size: 16,
                      color: hasHistory
                          ? const Color(0xFFB45309)
                          : AppTheme.inkSecondary,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      hasHistory
                          ? 'Adjusted for past no-shows ($noShowPercent% of students who said yes typically do not attend).'
                          : 'No past attendance logs yet. This estimate uses current student responses.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                        color: hasHistory
                            ? const Color(0xFF92400E)
                            : AppTheme.inkSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Expandable Calculation Explanation
            const SizedBox(height: 8),
            InkWell(
              onTap: () {
                setState(() {
                  _isExpanded = !_isExpanded;
                });
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calculate_outlined,
                      size: 18,
                      color: AppTheme.forestGreen,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _isExpanded ? 'Hide explanation' : 'How this was calculated',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: AppTheme.forestGreen,
                    ),
                  ],
                ),
              ),
            ),

            if (_isExpanded) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAF8F4),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE4E0D5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Calculation Breakdown',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _breakdownLine(
                      Icons.psychology_outlined,
                      p.isMlPrediction
                          ? 'Forecast method: Smart ML model (${p.modelVersion})'
                          : 'Forecast method: Simple rule-based estimate (${p.modelVersion})',
                      isBold: true,
                    ),
                    _breakdownLine(
                      Icons.people_outline_rounded,
                      'Current student requests: ${p.confirmedWantCount} asked for ${p.foodName}.',
                    ),
                    if (p.explanationFactors.isNotEmpty)
                      ...p.explanationFactors.map(
                        (f) => _breakdownLine(
                          Icons.check_circle_outline_rounded,
                          f,
                        ),
                      )
                    else if (hasHistory)
                      _breakdownLine(
                        Icons.history_rounded,
                        'Past no-show adjustment ($noShowPercent%): ${p.confirmedWantCount} x (1 - ${p.historicalNoShowRate.toStringAsFixed(2)}) = ${p.expectedDemand.toStringAsFixed(1)} portions.',
                      ),
                    if (p.p85UpperDemand > 0 || p.safetyMarginPortions > 0)
                      _breakdownLine(
                        Icons.shield_outlined,
                        'Busy-day upper estimate (p85): ${p.p85UpperDemand.toStringAsFixed(1)} portions (+${p.safetyMarginPortions} extra cushion portions).',
                      ),
                    _breakdownLine(
                      Icons.soup_kitchen_rounded,
                      'Recommended to cook: ${p.recommendedPortions} portions (about ${p.formattedQuantity}).',
                      isBold: true,
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: Color(0xFFE4E0D5)),
                    const SizedBox(height: 8),
                    const Text(
                      'What these terms mean',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.forestGreen,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _termExplanation(
                      icon: Icons.pie_chart_outline_rounded,
                      term: p.historicalTakeRate > 0
                          ? 'Take-rate (${(p.historicalTakeRate * 100).round()}%)'
                          : 'Take-rate',
                      explanation: p.historicalTakeRate > 0
                          ? 'Out of every 100 students who attend, about ${(p.historicalTakeRate * 100).round()} usually take ${p.foodName}.'
                          : 'Percentage of students who attend a meal that actually take this dish.',
                    ),
                    _termExplanation(
                      icon: Icons.delete_outline_rounded,
                      term: p.historicalWasteRate > 0
                          ? 'Waste-rate (${(p.historicalWasteRate * 100).round()}%)'
                          : 'Waste-rate',
                      explanation: p.historicalWasteRate > 0
                          ? 'In past meals, about ${(p.historicalWasteRate * 100).round()}% of cooked ${p.foodName} was left uneaten. High-waste dishes get trimmed down slightly.'
                          : 'Share of cooked food typically left uneaten in past meals. Helps trim excess.',
                    ),
                    _termExplanation(
                      icon: Icons.shield_outlined,
                      term: p.safetyMarginPortions > 0
                          ? 'p85 safety cushion (+${p.safetyMarginPortions} portions)'
                          : 'p85 safety cushion',
                      explanation:
                          'Extra buffer between our expected middle guess (p50) and a busy day (covering ~85% of days), so food does not run short.',
                    ),
                    _termExplanation(
                      icon: Icons.verified_outlined,
                      term: p.isMlPrediction && p.confidenceScore > 0
                          ? 'Model confidence ($confidencePct%)'
                          : 'Model confidence %',
                      explanation:
                          'How reliable this estimate is, based on past model accuracy and how many students responded to the menu.',
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _breakdownLine(
    IconData icon,
    String text, {
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 16, color: AppTheme.forestGreen),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: AppTheme.inkPrimary,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _termExplanation({
    required IconData icon,
    required String term,
    required String explanation,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: AppTheme.softSage,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 15, color: AppTheme.forestGreen),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  term,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.inkPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  explanation,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.inkSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
