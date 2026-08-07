import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/services/territory_service.dart';

final territoryServiceProvider = Provider<TerritoryService>((ref) => TerritoryService());
