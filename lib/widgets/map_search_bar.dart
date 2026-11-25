import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/address_result.dart';
import '../providers/address_search_provider.dart';

class MapSearchBar extends StatefulWidget {
  const MapSearchBar({
    super.key,
    required this.onSelected,
    required this.onFilter,
    required this.filterCount,
    required this.visibleCount,
    required this.totalCount,
  });
  final void Function(AddressResult) onSelected;
  final VoidCallback onFilter;
  final int filterCount;
  final int visibleCount;
  final int totalCount;
  @override
  State<MapSearchBar> createState() => _MapSearchBarState();
}

class _MapSearchBarState extends State<MapSearchBar> {
  late final TextEditingController _query;
  @override
  void initState() {
    super.initState();
    _query = TextEditingController(
      text: context.read<AddressSearchProvider?>()?.query ?? '',
    );
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = context.watch<AddressSearchProvider?>();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (search != null) ...[
                Expanded(
                  child: TextField(
                    controller: _query,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Cari alamat atau tempat',
                      isDense: true,
                      suffixIcon: _query.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Hapus pencarian',
                              onPressed: () {
                                _query.clear();
                                search.clear();
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: search.setQuery,
                    onSubmitted: (_) =>
                        search.isSearching ? null : search.search(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: search.isSearching ? null : search.search,
                  child: const Text('Cari'),
                ),
              ] else
                const Spacer(),
              IconButton(
                tooltip: 'Filter laporan',
                onPressed: widget.onFilter,
                icon: Badge(
                  isLabelVisible: widget.filterCount > 0,
                  label: Text('${widget.filterCount}'),
                  child: const Icon(Icons.filter_list),
                ),
              ),
            ],
          ),
          Text(
            '${widget.visibleCount} dari ${widget.totalCount} laporan',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (search != null) ...[
            if (search.isSearching)
              const LinearProgressIndicator(semanticsLabel: 'Mencari alamat'),
            if (search.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  search.error!,
                  style: TextStyle(color: colors.error),
                ),
              ),
            if (search.searched &&
                search.results.isEmpty &&
                !search.isSearching)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Alamat tidak ditemukan. Coba nama tempat yang lebih lengkap.',
                ),
              ),
            if (search.results.isNotEmpty)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 150),
                child: Card(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: search.results.length,
                    itemBuilder: (_, i) {
                      final address = search.results[i];
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.location_on_outlined),
                        title: Text(
                          address.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          search.select(address);
                          FocusScope.of(context).unfocus();
                          widget.onSelected(address);
                        },
                      );
                    },
                  ),
                ),
              ),
            if (search.selected != null && search.results.isEmpty)
              Text(
                search.selected!.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ],
      ),
    );
  }
}
