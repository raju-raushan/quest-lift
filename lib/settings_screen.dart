import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:quest_lift/update_profile_screen.dart';
import 'package:quest_lift/widgets/base_scaffold.dart';
import 'package:usage_stats/usage_stats.dart';

import 'package:installed_apps/app_info.dart';
import 'package:installed_apps/installed_apps.dart';
import 'package:quest_lift/admin_geo_picker.dart';

import 'services/auth_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const accent = Color(0xFF8B5CF6);
  static const bgColor = Color(0xFF0B0616);

  bool _usageGranted = false;
  bool _overlaysGranted = false;
  bool _locationGranted = false;

  bool _hardcoreMode = false;
  String _visualInterface = 'Neon Purple';

  String _codename = 'Wanderer';
  String _playerClass = 'MAGE';
  
  bool _isMentor = false;
  String _orgName = '';

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _loadUserPreferences();
  }

  Future<void> _checkPermissions() async {
    final usage = await UsageStats.checkUsagePermission() ?? false;
    final overlays = await FlutterForegroundTask.canDrawOverlays;
    final location = await Permission.location.isGranted;
    if (mounted) {
      setState(() {
        _usageGranted = usage;
        _overlaysGranted = overlays;
        _locationGranted = location;
      });
    }
  }

  Future<void> _loadUserPreferences() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      if (doc.exists) {
        final data = doc.data()!;
        if (mounted) {
          setState(() {
            _hardcoreMode = data['hardcoreFocus'] == true;
            _visualInterface = data['theme'] ?? 'Neon Purple';
            _codename = data['codename'] ?? data['name'] ?? 'Wanderer';
            _playerClass = data['playerClass'] ?? 'MAGE';
            final role = data['role'] ?? 'student';
            _isMentor = ['faculty', 'coach', 'manager'].contains(role);
            _orgName = data['orgName'] ?? '';
          });
        }
      }
    }
  }

  Future<void> _updatePreference(String key, dynamic value) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update(
        {key: value},
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BaseScaffold(
      showAiFab: false,
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, color: accent),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          "SYSTEM_CONFIG",
          style: GoogleFonts.orbitron(
            color: Colors.white,
            letterSpacing: 3,
            fontSize: 16,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            _buildSystemPermissions(),
            const SizedBox(height: 20),
            _buildSpecialInteractions(),
            const SizedBox(height: 20),
            if (_isMentor && _orgName.isNotEmpty && _orgName != 'Self' && _orgName != 'UNASSIGNED') ...[
              _buildManageGuild(),
              const SizedBox(height: 20),
            ],
            _buildAccountManagement(),
            const SizedBox(height: 30),
            _buildDisconnectButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: accent, size: 18),
        const SizedBox(width: 10),
        Text(
          title,
          style: GoogleFonts.orbitron(color: Colors.white, letterSpacing: 2),
        ),
      ],
    );
  }

  Widget _buildSystemPermissions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("SYSTEM_PERMISSIONS", LucideIcons.shieldCheck),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1E),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: Column(
            children: [
              _buildPermissionTile("Usage Access", _usageGranted, () async {
                await UsageStats.grantUsagePermission();
                _checkPermissions();
              }),
              const Divider(color: Color(0xFF2C2C34)),
              _buildPermissionTile(
                "Display Over Other Apps",
                _overlaysGranted,
                () async {
                  await FlutterForegroundTask.openSystemAlertWindowSettings();
                  _checkPermissions();
                },
              ),
              const Divider(color: Color(0xFF2C2C34)),
              _buildPermissionTile(
                "Location Services",
                _locationGranted,
                () async {
                  await openAppSettings();
                  _checkPermissions();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPermissionTile(
    String title,
    bool isGranted,
    VoidCallback onRepair,
  ) {
    return ListTile(
      title: Text(
        title,
        style: const TextStyle(color: Colors.white, fontSize: 13),
      ),
      subtitle: Text(
        isGranted ? "Granted" : "Denied",
        style: TextStyle(
          color: isGranted ? Colors.green : Colors.red,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
      trailing: isGranted
          ? const Icon(Icons.check_circle, color: Colors.green)
          : ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
                minimumSize: const Size(60, 30),
              ),
              onPressed: onRepair,
              child: const Text(
                "Repair",
                style: TextStyle(fontSize: 12, color: Colors.white),
              ),
            ),
    );
  }

  Widget _buildSpecialInteractions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("RPG_ENGINE_LAYER", LucideIcons.swords),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1E),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                title: const Text(
                  "Hardcore Focus Mode",
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                subtitle: const Text(
                  "Opening restricted apps deducts 10 XP.",
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                value: _hardcoreMode,
                activeTrackColor: Colors.redAccent,
                onChanged: (val) {
                  setState(() => _hardcoreMode = val);
                  _updatePreference('hardcoreFocus', val);
                },
                contentPadding: EdgeInsets.zero,
              ),
              const Divider(color: Color(0xFF2C2C34)),
              const SizedBox(height: 10),
              const Text(
                "VISUAL_INTERFACE",
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  _buildThemeChip("Neon Purple", Colors.purpleAccent),
                  _buildThemeChip("Crimson Red", Colors.redAccent),
                  _buildThemeChip("Cyber Green", Colors.greenAccent),
                ],
              ),
              const Divider(color: Color(0xFF2C2C34)),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(LucideIcons.smartphone, color: Colors.pinkAccent),
                title: const Text(
                  "Default Distracting Apps",
                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  "Pre-select apps to block during focus sessions",
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                trailing: const Icon(LucideIcons.chevronRight, color: Colors.white38),
                onTap: _showDefaultAppsSelector,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildThemeChip(String label, Color color) {
    final isSelected = _visualInterface == label;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: color.withValues(alpha: 0.2),
      backgroundColor: const Color(0xFF2C2C34),
      labelStyle: TextStyle(
        color: isSelected ? color : Colors.white70,
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
      side: BorderSide(color: isSelected ? color : Colors.transparent),
      onSelected: (val) {
        if (val) {
          setState(() => _visualInterface = label);
          _updatePreference('theme', label);
        }
      },
    );
  }

  Future<void> _showDefaultAppsSelector() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    List<String> selected = [];
    final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
    if (doc.exists && doc.data()!['settings'] != null) {
      final s = doc.data()!['settings']['defaultApps'];
      if (s != null) {
        selected = List<String>.from(s);
      }
    }

    // Show blank minimal loading while we fetch installed apps
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator(color: accent)),
    );

    List<AppInfo> installedApps = await InstalledApps.getInstalledApps(
      excludeSystemApps: false,
      withIcon: true,
    );
    installedApps.sort((a, b) => a.name.compareTo(b.name));

    if (!mounted) return;
    Navigator.pop(context); // pop the loading dialog

    String searchQuery = '';
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final filtered = installedApps.where((app) =>
              app.name.toLowerCase().contains(searchQuery.toLowerCase()) ||
              app.packageName.toLowerCase().contains(searchQuery.toLowerCase())
          ).toList();

          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.85,
            child: Column(
              children: [
                const SizedBox(height: 16),
                Text(
                  'DEFAULT DISTRACTING APPS',
                  style: GoogleFonts.orbitron(color: accent, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    style: const TextStyle(color: Colors.white),
                    onChanged: (val) => setModal(() => searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Search installed apps...',
                      hintStyle: const TextStyle(color: Colors.white24),
                      prefixIcon: const Icon(Icons.search, color: accent),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (ctx, i) {
                      final app = filtered[i];
                      final isSel = selected.contains(app.packageName);
                      return ListTile(
                        leading: app.icon != null ? Image.memory(app.icon!, width: 32) : const Icon(Icons.android, color: Colors.white24),
                        title: Text(app.name, style: const TextStyle(color: Colors.white, fontSize: 13)),
                        subtitle: Text(app.packageName, style: const TextStyle(color: Colors.white24, fontSize: 10)),
                        trailing: Checkbox(
                          value: isSel,
                          activeColor: accent,
                          onChanged: (val) {
                            setModal(() {
                              if (val == true) {
                                selected.add(app.packageName);
                              } else {
                                selected.remove(app.packageName);
                              }
                            });
                          },
                        ),
                        onTap: () {
                          setModal(() {
                            if (isSel) {
                              selected.remove(app.packageName);
                            } else {
                              selected.add(app.packageName);
                            }
                          });
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: accent),
                      onPressed: () async {
                        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
                          'settings': {'defaultApps': selected}
                        }, SetOptions(merge: true));
                        if (mounted) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Default apps saved!')));
                        }
                      },
                      child: Text('SAVE DEFAULTS (${selected.length})', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildManageGuild() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("GUILD_ADMIN", LucideIcons.building),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1E),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: ListTile(
            leading: const Icon(LucideIcons.mapPin, color: Colors.greenAccent),
            title: const Text(
              "Manage Guild Settings",
              style: TextStyle(color: Colors.white),
            ),
            subtitle: Text(
              "Update $_orgName location and details",
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
            trailing: const Icon(LucideIcons.chevronRight, color: Colors.white38),
            onTap: _showManageGuildDialog,
          ),
        ),
      ],
    );
  }

  Future<void> _showManageGuildDialog() async {
    final nameCtrl = TextEditingController(text: _orgName);
    final latCtrl = TextEditingController();
    final lngCtrl = TextEditingController();
    final radiusCtrl = TextEditingController(text: '50');

    final docSnap = await FirebaseFirestore.instance.collection('guilds').doc(_orgName).get();
    if (docSnap.exists) {
      final data = docSnap.data()!;
      if (data['geoLat'] != null) latCtrl.text = data['geoLat'].toString();
      if (data['geoLng'] != null) lngCtrl.text = data['geoLng'].toString();
      if (data['geoRadius'] != null) radiusCtrl.text = data['geoRadius'].toString();
    }

    if (!mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A1A1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 16, right: 16, top: 20
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text("MANAGE GUILD", style: GoogleFonts.orbitron(color: accent, fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Guild Name (Display)',
                    labelStyle: const TextStyle(color: Colors.white54),
                    enabledBorder: const OutlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                    focusedBorder: const OutlineInputBorder(borderSide: BorderSide(color: accent)),
                  ),
                ),
                const SizedBox(height: 16),
                Theme(
                  data: ThemeData.dark().copyWith(
                     inputDecorationTheme: const InputDecorationTheme(fillColor: Color(0xFF0B0616)),
                  ),
                  child: AdminGeoSection(latCtrl: latCtrl, lngCtrl: lngCtrl, radiusCtrl: radiusCtrl),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: accent),
                    onPressed: () async {
                      final newLat = double.tryParse(latCtrl.text);
                      final newLng = double.tryParse(lngCtrl.text);
                      final newRadius = double.tryParse(radiusCtrl.text);
                      final updates = <String, dynamic>{};
                      if (newLat != null && newLng != null) {
                        updates['geoLat'] = newLat;
                        updates['geoLng'] = newLng;
                        if (newRadius != null) updates['geoRadius'] = newRadius;
                      }
                      if (nameCtrl.text.trim().isNotEmpty) {
                        updates['name'] = nameCtrl.text.trim();
                      }
                      if (updates.isNotEmpty) {
                        await FirebaseFirestore.instance.collection('guilds').doc(_orgName).set(updates, SetOptions(merge: true));
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Guild settings updated!')));
                        }
                      }
                      if (mounted) Navigator.pop(context);
                    },
                    child: const Text('SAVE CHANGES', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 30),
              ],
            ),
          ),
        );
      }
    );
  }

  Widget _buildAccountManagement() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle("ACCOUNT_MANAGEMENT", LucideIcons.user),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1E),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(LucideIcons.edit, color: Colors.blueAccent),
                title: const Text(
                  "Update Profile",
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: Text(
                  "Codename: $_codename | Class: $_playerClass",
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const UpdateProfileScreen(),
                    ),
                  ).then((_) => _loadUserPreferences());
                },
              ),
              const Divider(color: Color(0xFF2C2C34), height: 1),
              ListTile(
                leading: const Icon(
                  LucideIcons.history,
                  color: Colors.orangeAccent,
                ),
                title: const Text(
                  "Reset Quest History",
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () async {
                  final user = FirebaseAuth.instance.currentUser;
                  if (user != null) {
                    // Logic to delete quest history
                    final quests = await FirebaseFirestore.instance
                        .collection('users')
                        .doc(user.uid)
                        .collection('quests')
                        .get();
                    for (var doc in quests.docs) {
                      await doc.reference.delete();
                    }
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text("Quest History Reset Successfully."),
                        ),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDisconnectButton() {
    return OutlinedButton.icon(
      onPressed: () async {
        await AuthService().logout();
        if (mounted) Navigator.of(context).pushReplacementNamed('/');
      },
      icon: const Icon(Icons.exit_to_app, color: Colors.redAccent),
      label: const Text(
        "LOGOUT",
        style: TextStyle(
          color: Colors.redAccent,
          letterSpacing: 1,
          fontWeight: FontWeight.bold,
        ),
      ),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 15),
        minimumSize: const Size(double.infinity, 50),
        side: const BorderSide(color: Colors.redAccent, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}
