import 'package:material_ui/material_ui.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/services/itinerary_api_client.dart';

class ItineraryPlannerScreen extends StatefulWidget {
  const ItineraryPlannerScreen({super.key, required this.apiClient});

  final ItineraryApiClient apiClient;

  @override
  State<ItineraryPlannerScreen> createState() => _ItineraryPlannerScreenState();
}

class _ItineraryPlannerScreenState extends State<ItineraryPlannerScreen> {
  static const Map<String, String> _destinations = {
    'da-lat': 'Đà Lạt',
  };

  static const Map<String, String> _preferenceOptions = {
    'good_food': 'Đồ ăn ngon',
    'nice_views': 'Cảnh đẹp',
    'rest': 'Nghỉ ngơi',
    'less_travel': 'Ít di chuyển',
    'lodging_quality': 'Lưu trú chất lượng',
    'total_comfort': 'Thoải mái tổng thể',
  };

  String _selectedDestinationId = 'da-lat';
  int _selectedDays = 2;
  BudgetMode _selectedBudgetMode = BudgetMode.saving;
  final Set<String> _selectedPreferences = {'good_food'};

  bool _isLoading = false;
  String? _errorMessage;
  Itinerary? _itinerary;

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final result = await widget.apiClient.generateItinerary(
        GenerateItineraryRequest(
          destinationId: _selectedDestinationId,
          days: _selectedDays,
          budgetMode: _selectedBudgetMode,
          preferences: _selectedPreferences.toList()..sort(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _itinerary = result;
      });
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _errorMessage = err.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TravelApp')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildInputCard(context),
            const SizedBox(height: 16),
            if (_isLoading) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 8),
              const Text('Đang tạo Itinerary từ dữ liệu Place đã kiểm chứng...'),
            ],
            if (_errorMessage != null) _buildErrorBanner(context, _errorMessage!),
            if (_itinerary != null) _buildItineraryView(context, _itinerary!),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(BuildContext context) {
    final modeHelper = _selectedBudgetMode == BudgetMode.saving
        ? 'Ưu tiên quán bình dân, vé rẻ/miễn phí, lưu trú saving/moderate và di chuyển gọn.'
        : 'Ưu tiên tiện nghi, nghỉ ngơi, chất lượng trải nghiệm và di chuyển xe riêng/taxi.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Lập Itinerary tự túc',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _selectedDestinationId,
              decoration: const InputDecoration(
                labelText: 'Destination',
                border: OutlineInputBorder(),
              ),
              items: _destinations.entries
                  .map(
                    (entry) => DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _selectedDestinationId = value);
                }
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Text('Số ngày:'),
                const SizedBox(width: 12),
                DropdownButton<int>(
                  value: _selectedDays,
                  items: List.generate(
                    14,
                    (idx) => DropdownMenuItem(
                      value: idx + 1,
                      child: Text('${idx + 1} ngày'),
                    ),
                  ),
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedDays = value);
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('Trục ngân sách (BudgetMode):'),
            const SizedBox(height: 6),
            SegmentedButton<BudgetMode>(
              segments: const [
                ButtonSegment<BudgetMode>(
                  value: BudgetMode.saving,
                  label: Text('Tiết kiệm (saving)'),
                ),
                ButtonSegment<BudgetMode>(
                  value: BudgetMode.comfort,
                  label: Text('Thoải mái (comfort)'),
                ),
              ],
              selected: {_selectedBudgetMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) {
                  setState(() => _selectedBudgetMode = selection.first);
                }
              },
            ),
            const SizedBox(height: 6),
            Text(
              modeHelper,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const Text('Sở thích tách biệt (preferences):'),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _preferenceOptions.entries.map((entry) {
                final selected = _selectedPreferences.contains(entry.key);
                return FilterChip(
                  label: Text(entry.value),
                  selected: selected,
                  onSelected: (isSelected) {
                    setState(() {
                      if (isSelected) {
                        _selectedPreferences.add(entry.key);
                      } else {
                        _selectedPreferences.remove(entry.key);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                child: const Text('Tạo Itinerary'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
        ),
      ),
    );
  }

  Widget _buildBreakdownChips(
    BuildContext context,
    CostBreakdown breakdown,
    String currency,
  ) {
    final entries = [
      ('Ăn uống', breakdown.food),
      ('Vé', breakdown.tickets),
      ('Di chuyển', breakdown.movement),
      ('Lưu trú', breakdown.lodging),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: entries
          .map(
            (entry) => Chip(
              visualDensity: VisualDensity.compact,
              label: Text('${entry.$1}: ${formatCurrency(entry.$2, currency)}'),
            ),
          )
          .toList(),
    );
  }

  Widget _buildItineraryView(BuildContext context, Itinerary itinerary) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${itinerary.destinationName} • ${itinerary.daysCount} ngày',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  'BudgetMode: ${itinerary.budgetMode.wireValue} • '
                  'Tổng dự kiến: ${formatCurrency(itinerary.totalEstCost, itinerary.currency)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  itinerary.budgetMode == BudgetMode.saving
                      ? 'Chế độ tiết kiệm: ưu tiên ăn/ở/vé hợp lý và di chuyển gọn.'
                      : 'Chế độ thoải mái: ưu tiên nghỉ ngơi, tiện nghi và di chuyển xe riêng/taxi.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                _buildBreakdownChips(
                  context,
                  itinerary.costBreakdown,
                  itinerary.currency,
                ),
                if (itinerary.estCostIsEstimate)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      itinerary.costLabel,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final day in itinerary.days) _buildDayCard(context, day, itinerary.currency),
      ],
    );
  }

  Widget _buildDayCard(BuildContext context, ItineraryDay day, String currency) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Ngày ${day.dayNumber}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  'Ước tính: ${formatCurrency(day.dayEstCost, currency)}',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildBreakdownChips(context, day.costBreakdown, currency),
            const Divider(),
            for (final item in day.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text('${item.order}')),
                title: Text(item.name),
                subtitle: Text(
                  '${item.timeSlot} • ${item.placeType.wireValue} • '
                  'Mức giá Place: ${item.budgetTier.wireValue}\n'
                  'Khoảng giá: ${formatPriceRange(item.priceMin, item.priceMax, currency)} • '
                  '${item.avgDurationMins} phút\n'
                  '(${item.lat.toStringAsFixed(4)}, ${item.lng.toStringAsFixed(4)})'
                  '${item.movementEstCost > 0 ? '\nDi chuyển (${item.movementMode.wireValue}): +${formatCurrency(item.movementEstCost, currency)}' : ''}',
                ),
                trailing: Text(formatCurrency(item.estCost, currency)),
              ),
          ],
        ),
      ),
    );
  }
}
