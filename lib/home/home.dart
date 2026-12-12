import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' hide Image;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nexthub_core/nexthub_core.dart';
import '../search/search_page.dart';

part 'home_page.dart';
part 'home_harbor.dart';
part 'home_library_data.dart';
part 'home_upcoming.dart';
part 'home_nav.dart';
part 'home_sections.dart';
part 'home_peek.dart';
part 'home_tablet.dart';
part 'home_cards.dart';
part 'home_pages.dart';
part 'home_library_tabs.dart';
part 'home_library_filter.dart';
part 'home_library_views.dart';
part 'home_library_local.dart';
part 'home_library_servers.dart';
part 'home_widgets.dart';
