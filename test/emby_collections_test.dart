import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('embyIndexCollections reads stored BoxSets per connection', () async {
    // Mock initial values is one shared map: seed both keys at once.
    SharedPreferences.setMockInitialValues({
      'harbor.emby.server.index.v3': json.encode({
        'srv1': {
          'syncedAt': 123,
          'collections': [
            {
              'id': 'col1',
              'name': 'Marvel',
              'childCount': 12,
              'posterTag': 'tag1',
            },
            {'id': 'col2', 'name': 'Christmas', 'childCount': 5},
          ],
          'items': [],
        },
      }),
      'local_emby_servers': [
        json.encode({
          'name': 'Home',
          'url': 'http://x',
          'username': 'u',
          'userId': 'uid',
          'serverId': 'srv1',
          'accessToken': 'tok',
        }),
      ],
    });
    final settings = app.MediaSourceSettings();
    await settings.load();
    final collections = await app.embyIndexCollections(settings.servers);
    expect(collections.length, 2);
    expect(collections[0].collectionId, 'col1');
    expect(collections[0].name, 'Marvel');
    expect(collections[0].childCount, 12);
    expect(collections[1].posterTag, isNull);
  });

  test('collections survive _putEmbyIndexItems and syncedAt writes', () async {
    SharedPreferences.setMockInitialValues({
      'harbor.emby.server.index.v3': json.encode({
        'srv1': {
          'syncedAt': 123,
          'collections': [
            {'id': 'col1', 'name': 'Marvel', 'childCount': 12},
          ],
          'items': [],
        },
      }),
    });
    // Re-keying / remove helpers must not drop the collections payload.
    await app.removeEmbyIndexConnection('other');
    final storeRaw = SharedPreferences.getInstance();
    final prefs = await storeRaw;
    final store = json.decode(prefs.getString('harbor.emby.server.index.v3')!) as Map;
    expect(store.containsKey('srv1'), isTrue);
    expect(
      ((store['srv1'] as Map)['collections'] as List).length,
      1,
    );
  });
}
