import 'package:dart_twitter_api/twitter_api.dart';
import 'package:flutter/services.dart' hide Size;
import 'package:material_ui/material_ui.dart' hide Size;

import 'package:quax/tweet/_card_frame.dart';
import 'package:quax/tweet/_media.dart';

part 'markdown_entity.dart';
part 'media_entity.dart';
part 'tweet_entity.dart';
part 'link_entity.dart';
part 'divider_entity.dart';

sealed class EntityValue {
  const EntityValue();
}
