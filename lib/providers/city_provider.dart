import 'package:flutter_riverpod/flutter_riverpod.dart';

class CityState {
  final String? cityId;
  final String? cityName;
  CityState({this.cityId, this.cityName});
}

class CityNotifier extends StateNotifier<CityState> {
  CityNotifier() : super(CityState());

  void set(String cityId, String cityName) {
    state = CityState(cityId: cityId, cityName: cityName);
  }
}

final cityProvider = StateNotifierProvider<CityNotifier, CityState>((ref) => CityNotifier());
