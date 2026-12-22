import 'package:equatable/equatable.dart';

import '../../../../data/models/plant_model.dart';

abstract class HomeState extends Equatable {
  const HomeState();
  @override
  List<Object?> get props => [];
}

class HomeInitial extends HomeState {}

class HomeLoading extends HomeState {}

class HomeLoaded extends HomeState {
  final List<PlantSummary> plants;
  final String searchQuery;
  final String? selectedSpecies;
  final bool isRefreshing;

  const HomeLoaded(
    this.plants, {
    this.searchQuery = '',
    this.selectedSpecies,
    this.isRefreshing = false,
  });

  List<PlantSummary> get filteredPlants {
    return plants.where((p) {
      if (selectedSpecies != null && p.species != selectedSpecies) {
        return false;
      }
      if (searchQuery.isNotEmpty) {
        final q = searchQuery.toLowerCase();
        final matchName = p.name.toLowerCase().contains(q);
        final matchLoc = p.location?.toLowerCase().contains(q) ?? false;
        if (!matchName && !matchLoc) return false;
      }
      return true;
    }).toList();
  }

  HomeLoaded copyWith({
    List<PlantSummary>? plants,
    String? searchQuery,
    String? selectedSpecies,
    bool clearSpecies = false,
    bool? isRefreshing,
  }) => HomeLoaded(
    plants ?? this.plants,
    searchQuery: searchQuery ?? this.searchQuery,
    selectedSpecies: clearSpecies
        ? null
        : (selectedSpecies ?? this.selectedSpecies),
    isRefreshing: isRefreshing ?? this.isRefreshing,
  );

  @override
  List<Object?> get props => [
    plants,
    searchQuery,
    selectedSpecies,
    isRefreshing,
  ];
}

class HomeError extends HomeState {
  final String message;
  const HomeError(this.message);
  @override
  List<Object?> get props => [message];
}
