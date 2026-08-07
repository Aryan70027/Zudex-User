import '../../providers/providers.dart';
// Displays the full list of live vendors with simple search.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/vendor.dart';
import '../../core/services/data_service.dart';
import 'store_detail_page.dart';
import '../../widgets/store_card.dart';
import '../../widgets/search_bar.dart';
import '../../providers/city_provider.dart';

class StoreListPage extends ConsumerStatefulWidget {
  const StoreListPage({super.key});

  @override
  ConsumerState<StoreListPage> createState() => _StoreListPageState();
}

class _StoreListPageState extends ConsumerState<StoreListPage> {
  String _query = '';
  bool _loading = true;
  List<Vendor> _vendors = const [];
  String? _loadedCityId;
  late final DataService _dataService;

  @override
  void initState() {
    super.initState();
    _dataService = ref.read(dataServiceProvider);
    Future<void>.microtask(_loadVendors);
  }

  Future<void> _loadVendors() async {
    final cityId = ref.read(cityProvider).cityId;
    final vendors = await _dataService.fetchLiveVendors(cityId: cityId, limit: 100);
    if (!mounted) return;
    setState(() {
      _vendors = vendors;
      _loading = false;
      _loadedCityId = cityId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cityState = ref.watch(cityProvider);
    final activeCityId = cityState.cityId;
    if (!_loading && _loadedCityId != activeCityId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _loading = true);
        _loadVendors();
      });
    }
    final List<Vendor> vendors = _vendors.where((vendor) {
      final matchesCity = activeCityId == null ? true : vendor.cityId == activeCityId;
      final matchesQuery = _query.isEmpty ? true : vendor.name.toLowerCase().contains(_query.toLowerCase());
      return matchesCity && matchesQuery;
    }).toList()
      ..sort((a, b) {
        final statusCompare = (a.isOpen == b.isOpen) ? 0 : (a.isOpen ? -1 : 1);
        if (statusCompare != 0) return statusCompare;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return Scaffold(
      appBar: AppBar(title: const Text('All stores')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: vendors.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ZudexSearchBar(
                  hintText: 'Search stores',
                  onChanged: (value) => setState(() => _query = value),
                ),
                const SizedBox(height: 16),
              ],
            );
          }
          final vendor = vendors[index - 1];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: StoreCard(
              vendor: vendor,
              showDistance: null,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StoreDetailPage(vendorId: vendor.id, vendor: vendor),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
