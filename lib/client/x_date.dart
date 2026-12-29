// ignore: implementation_imports - convertTwitterDateTime is not exported by twitter_api.dart
import 'package:dart_twitter_api/src/utils/date_utils.dart';

/// Reads a date as X writes it, or as QuaX saved it.
DateTime? dateOfX(dynamic date) => convertTwitterDateTime(date as String?);
