import 'package:book/model/color_model.dart';
import 'package:book/model/explore_model.dart';
import 'package:book/model/home_model.dart';
import 'package:book/model/search_model.dart';
import 'package:book/model/shelf_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Global ChangeNotifier-backed providers (Riverpod).
final searchModelProvider =
    ChangeNotifierProvider<SearchModel>((ref) => SearchModel());
final exploreModelProvider =
    ChangeNotifierProvider<ExploreModel>((ref) => ExploreModel());
final homeModelProvider =
    ChangeNotifierProvider<HomeModel>((ref) => HomeModel());
final colorModelProvider =
    ChangeNotifierProvider<ColorModel>((ref) => ColorModel());
final shelfModelProvider =
    ChangeNotifierProvider<ShelfModel>((ref) => ShelfModel());
