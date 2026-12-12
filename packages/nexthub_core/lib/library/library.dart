import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' hide Image;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../addons/addons.dart';
import '../data/data.dart';
import '../player/player.dart';
import '../screens/screens.dart';
import '../services/dbg_log.dart';
import '../services/stremio_account.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import '../theme/theme.dart';
import '../widgets/harbor_badges.dart';
import '../widgets/held_context_menu.dart';
import '../widgets/media_context_menu.dart';

part 'continue_watching_artwork.dart';
part 'cw_dismiss.dart';
part 'downloads_page.dart';
part 'library_page.dart';
