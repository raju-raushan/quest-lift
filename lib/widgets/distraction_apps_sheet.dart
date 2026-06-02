import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:quest_lift/services/play_store_scraper.dart';
import 'package:cached_network_image/cached_network_image.dart';

class DistractionAppsSheet extends StatefulWidget {
  final List<String> initialSelectedPkgs;
  const DistractionAppsSheet({super.key, this.initialSelectedPkgs = const []});

  @override
  State<DistractionAppsSheet> createState() => _DistractionAppsSheetState();
}

class _DistractionAppsSheetState extends State<DistractionAppsSheet> {
  final Set<String> _selectedPkgs = {};
  final Map<String, PlayStoreApp> _selectedAppDetails = {};

  final TextEditingController _searchCtrl = TextEditingController();
  bool _isSearching = false;
  List<PlayStoreApp> _searchResults = [];

  @override
  void initState() {
    super.initState();
    for (var pkg in widget.initialSelectedPkgs) {
      _selectedPkgs.add(pkg);
      // Try to find full details from local DB first
      final knownApp = PlayStoreScraper.getAppById(pkg);
      if (knownApp != null) {
        _selectedAppDetails[pkg] = knownApp;
      } else {
        _selectedAppDetails[pkg] = PlayStoreApp(
          id: pkg,
          title: pkg, // Fallback if not in local DB
          developer: '',
          rating: 0.0,
          iconUrl: '',
        );
      }
    }
  }

  void _confirm() {
    Navigator.pop(context, _selectedPkgs.toList());
  }

  Future<void> _performSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
      });
      return;
    }
    setState(() {
      _isSearching = true;
    });

    final results = await PlayStoreScraper.searchApps(query.trim());

    if (mounted) {
      setState(() {
        _searchResults = results;
        _isSearching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const Color dangerColor = Color(0xFFFF4C6A);
    const Color amberColor = Color(0xFFD97706);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      child: FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white12,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Icon(Icons.shield_rounded, color: dangerColor, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'SELECT DISTRACTIONS TO BLOCK',
                    style: GoogleFonts.orbitron(
                      color: amberColor,
                      fontSize: 14,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Search the Play Store and select offending apps (e.g. PUBG, Instagram):',
              style: TextStyle(
                color: Colors.white54,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),

            // Search Bar
            TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white),
              onSubmitted: _performSearch,
              decoration: InputDecoration(
                hintText: 'Search Play Store...',
                hintStyle: const TextStyle(color: Colors.white24),
                prefixIcon: const Icon(Icons.search, color: dangerColor),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.send_rounded, color: amberColor),
                  onPressed: () => _performSearch(_searchCtrl.text),
                ),
                filled: true,
                fillColor: const Color(0xFF0D0A1A),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Active Selections
            if (_selectedPkgs.isNotEmpty) ...[
              const Text(
                'Selected:',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _selectedPkgs.map((pkg) {
                  final app = _selectedAppDetails[pkg];
                  return ActionChip(
                    label: Text(
                      app?.title ?? pkg,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                    avatar: const Icon(
                      Icons.close,
                      size: 14,
                      color: Colors.white,
                    ),
                    backgroundColor: dangerColor.withValues(alpha: .2),
                    side: BorderSide(color: dangerColor.withValues(alpha: .5)),
                    onPressed: () {
                      setState(() {
                        _selectedPkgs.remove(pkg);
                        _selectedAppDetails.remove(pkg);
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],

            // Results List
            Expanded(
              child: _isSearching
                  ? const Center(
                      child: CircularProgressIndicator(color: amberColor),
                    )
                  : _searchResults.isEmpty
                  ? const Center(
                      child: Text(
                        'No apps found on Play Store',
                        style: TextStyle(color: Colors.white24),
                      ),
                    )
                  : ListView.builder(
                      itemCount: _searchResults.length,
                      itemBuilder: (context, index) {
                        final app = _searchResults[index];
                        final isSelected = _selectedPkgs.contains(app.id);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: app.iconUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: app.iconUrl,
                                  width: 40,
                                  height: 40,
                                  errorWidget: (context, url, error) => const Icon(
                                    Icons.android,
                                    color: Colors.white24,
                                  ),
                                )
                              : const Icon(
                                  Icons.android,
                                  color: Colors.white24,
                                ),
                          title: Text(
                            app.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                app.developer.isNotEmpty
                                    ? '${app.developer} • ⭐ ${app.rating}'
                                    : app.id,
                                style: const TextStyle(
                                  color: Colors.white38,
                                  fontSize: 11,
                                ),
                              ),
                              if (app.developer.isNotEmpty)
                                Text(
                                  app.id,
                                  style: const TextStyle(
                                    color: Colors.white24,
                                    fontSize: 10,
                                  ),
                                ),
                            ],
                          ),
                          trailing: Checkbox(
                            value: isSelected,
                            activeColor: dangerColor,
                            onChanged: (val) {
                              setState(() {
                                if (val == true) {
                                  _selectedPkgs.add(app.id);
                                  _selectedAppDetails[app.id] = app;
                                } else {
                                  _selectedPkgs.remove(app.id);
                                  // keep detail just in case, or remove
                                }
                              });
                            },
                          ),
                          onTap: () {
                            setState(() {
                              if (!isSelected) {
                                _selectedPkgs.add(app.id);
                                _selectedAppDetails[app.id] = app;
                              } else {
                                _selectedPkgs.remove(app.id);
                              }
                            });
                          },
                        );
                      },
                    ),
            ),

            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                icon: const Icon(Icons.lock_rounded, size: 20),
                label: Text(
                  'ENFORCE LOCK (${_selectedPkgs.length})',
                  style: GoogleFonts.orbitron(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: dangerColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.white10,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: _selectedPkgs.isEmpty ? null : _confirm,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
