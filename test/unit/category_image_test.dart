import 'package:ayubo_customer_app/l10n/app_localizations.dart';
import 'package:ayubo_customer_app/screens/admin_category_form_screen.dart';
import 'package:ayubo_customer_app/services/api_service.dart';
import 'package:ayubo_customer_app/widgets/home/home_categories_section.dart';
import 'package:ayubo_customer_app/widgets/image_manager.dart';
import 'package:ayubo_customer_app/widgets/product_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _CategoryApi implements ApiService {
  final int? imageId;
  final saved = <Map<String, dynamic>>[];

  _CategoryApi({this.imageId});

  @override
  Future<List<Map<String, dynamic>>> adminCategories({String? lang}) async =>
      [];

  @override
  Future<Map<String, dynamic>> adminGetCategory(int id) async => {
    'id': id,
    'slug': 'tea',
    'sort_order': 0,
    'active': true,
    'translations': {
      'de': {'name': 'Tee', 'description': 'Bio-Tee'},
    },
    'image_media_id': imageId,
  };

  @override
  Future<void> adminCreateCategory(Map<String, dynamic> body) async {
    saved.add(body);
  }

  @override
  Future<void> adminUpdateCategory(int id, Map<String, dynamic> body) async {
    saved.add(body);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: child,
);

Future<void> _fillCreationFields(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Slug'), 'tea');
  final names = find.widgetWithText(TextFormField, 'Category name');
  await tester.ensureVisible(names.first);
  await tester.enterText(names.first, 'Tea');
  await tester.ensureVisible(names.last);
  await tester.enterText(names.last, 'Tee');
}

Future<void> _save(WidgetTester tester, String text) async {
  final save = find.text(text);
  await tester.scrollUntilVisible(
    save,
    220,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(save);
  await tester.pumpAndSettle();
}

const _image = {'id': 8, 'url': 'https://images.example.test/tea.webp'};

void main() {
  for (final withImage in [false, true]) {
    testWidgets('category creation with image = $withImage', (tester) async {
      final api = _CategoryApi();
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_app(AdminCategoryFormScreen(api: api)));
      await tester.pumpAndSettle();
      await _fillCreationFields(tester);
      if (withImage) {
        tester.widget<ImageManager>(find.byType(ImageManager)).onChanged([
          _image,
        ]);
        await tester.pump();
        expect(
          tester.widget<ProductImage>(find.byType(ProductImage)).url,
          _image['url'],
        );
      }
      await _save(tester, 'Save Category');
      expect(api.saved.single.containsKey('image_media_id'), withImage);
      expect(api.saved.single['image_media_id'], withImage ? 8 : null);
      expect(api.saved.single['translations']['de']['name'], 'Tee');
    });
  }

  for (final remove in [false, true]) {
    testWidgets('editing only the category image, remove = $remove', (
      tester,
    ) async {
      final api = _CategoryApi(imageId: 7);
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _app(AdminCategoryFormScreen(categoryId: 1, api: api)),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ImageManager>(find.byType(ImageManager))
            .images
            .single['id'],
        7,
      );
      if (remove) {
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Remove image'));
      } else {
        tester.widget<ImageManager>(find.byType(ImageManager)).onChanged([
          _image,
        ]);
      }
      await tester.pumpAndSettle();
      await _save(tester, 'Save Changes');
      expect(api.saved.single, {'image_media_id': remove ? null : 8});
    });
  }

  testWidgets(
    'Home card accepts a replacement URL and keeps the bundled fallback',
    (tester) async {
      Future<void> show(String? url) async {
        await tester.pumpWidget(
          _app(
            Scaffold(
              body: HomeCategoriesSection(
                user: null,
                categories: [
                  {'id': 1, 'name': 'Tee', 'image_url': url},
                ],
              ),
            ),
            locale: const Locale('de'),
          ),
        );
        await tester.pumpAndSettle();
      }

      final image = find.byType(ProductImage);
      await show(null);
      expect(tester.widget<ProductImage>(image).url, isNull);
      expect(find.text('Tee'), findsOneWidget);
      await show('https://images.example.test/original.webp');
      expect(tester.widget<ProductImage>(image).url, endsWith('original.webp'));
      await show(_image['url'] as String);
      expect(tester.widget<ProductImage>(image).url, _image['url']);
      await show('invalid URL');
      expect(tester.widget<ProductImage>(image).url, isNull);
      final fallback = tester.widget<ProductImage>(image).fallback as Image;
      expect(
        (fallback.image as AssetImage).assetName,
        'assets/images/tea plantation.jpg',
      );
    },
  );
}
