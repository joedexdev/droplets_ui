import 'package:liquid_ui/liquid_ui.dart';
import 'package:material_ui/material_ui.dart';

class SearchDemo extends StatefulWidget {
  const SearchDemo({super.key});
  @override
  State<SearchDemo> createState() => _SearchDemoState();
}

class _SearchDemoState extends State<SearchDemo> {
  final controller = SearchController();
  String? selected;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 300),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LiquidSearchAnchor.bar(
          searchController: controller,
          barHintText: 'Find a city',
          suggestionsBuilder: (context, search) => [
            for (final city in [
              'Cairo',
              'Dahab',
              'Istanbul',
              'Alexandria',
            ].where((c) => c.toLowerCase().contains(search.text.toLowerCase())))
              ListTile(
                title: Text(city),
                onTap: () {
                  search.closeView(city);
                  setState(() => selected = city);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(selected ?? 'Search for a destination'),
      ],
    ),
  );
}
