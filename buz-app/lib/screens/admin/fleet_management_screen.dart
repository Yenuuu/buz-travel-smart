import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class FleetManagementScreen extends StatefulWidget {
  const FleetManagementScreen({super.key});

  @override
  State<FleetManagementScreen> createState() => _FleetManagementScreenState();
}

class _FleetManagementScreenState extends State<FleetManagementScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _api = ApiService();
  late final TabController _tabController;
  List<dynamic> _buses = [];
  List<dynamic> _drivers = [];
  List<dynamic> _routes = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _api.get('/api/admin/buses'),
        _api.get('/api/admin/drivers'),
        _api.get('/api/admin/routes'),
      ]);
      if (!mounted) return;
      setState(() {
        _buses = results[0] as List;
        _drivers = results[1] as List;
        _routes = results[2] as List;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showMessage('Could not load fleet data: $e');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _statusLabel(dynamic value) => value?.toString() ?? 'UNKNOWN';

  Future<bool> _confirm({
    required String title,
    required String message,
    String action = 'Confirm',
    Color actionColor = sosRed,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: actionColor),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _deleteBus(dynamic bus) async {
    final confirmed = await _confirm(
      title: 'Remove bus?',
      message:
          'This removes ${bus['plateNumber']} from passenger search, device login, and driver assignments. Historical trips/bookings are kept when needed.',
      action: 'Remove',
    );
    if (!confirmed) return;

    try {
      final result = await _api.delete('/api/admin/buses/${bus['id']}');
      _showMessage(result['message'] ?? 'Bus removed');
      await _loadData();
    } catch (e) {
      _showMessage('Could not remove bus: $e');
    }
  }

  Future<void> _deleteDriver(dynamic driver) async {
    final confirmed = await _confirm(
      title: 'Remove driver?',
      message:
          'This removes ${driver['name']} from bus device selection and active assignments. Historical trips are kept when needed.',
      action: 'Remove',
    );
    if (!confirmed) return;

    try {
      final result = await _api.delete('/api/admin/drivers/${driver['id']}');
      _showMessage(result['message'] ?? 'Driver removed');
      await _loadData();
    } catch (e) {
      _showMessage('Could not remove driver: $e');
    }
  }

  void _showBusPasswordSheet(dynamic bus) {
    final passwordCtrl = TextEditingController();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Change Bus Password',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(bus['plateNumber'] ?? '',
                  style: GoogleFonts.inter(color: textMuted)),
              const SizedBox(height: 16),
              _field('New password', passwordCtrl, obscure: true),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.lock_reset),
                  label: const Text('Update Password'),
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (passwordCtrl.text.trim().length < 4) {
                            _showMessage(
                                'Password must be at least 4 characters');
                            return;
                          }
                          setSheetState(() => isSaving = true);
                          try {
                            await _api.patch(
                              '/api/admin/buses/${bus['id']}/password',
                              {'password': passwordCtrl.text.trim()},
                            );
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            _showMessage('Bus password updated');
                          } catch (e) {
                            setSheetState(() => isSaving = false);
                            _showMessage('Could not update password: $e');
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDriverPinSheet(dynamic driver) {
    final pinCtrl = TextEditingController();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Change Driver PIN',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(driver['name'] ?? '',
                  style: GoogleFonts.inter(color: textMuted)),
              const SizedBox(height: 16),
              _field('New 4-digit PIN', pinCtrl,
                  keyboardType: TextInputType.number, obscure: true),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.pin),
                  label: const Text('Update PIN'),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final pin = pinCtrl.text.trim();
                          if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
                            _showMessage('PIN must be exactly 4 digits');
                            return;
                          }
                          setSheetState(() => isSaving = true);
                          try {
                            await _api.patch(
                              '/api/admin/drivers/${driver['id']}/pin',
                              {'pin': pin},
                            );
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            _showMessage('Driver PIN updated');
                          } catch (e) {
                            setSheetState(() => isSaving = false);
                            _showMessage('Could not update PIN: $e');
                          }
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showBusEditSheet(dynamic bus) {
    final plateCtrl = TextEditingController(text: bus['plateNumber'] ?? '');
    final timeSlotsCtrl = TextEditingController(text: bus['timeSlots'] ?? '');
    final seatPlanCtrl = TextEditingController(text: bus['seatPlanJson'] ?? '');
    String type = bus['type'] ?? 'AC';
    String status = bus['status'] ?? 'PENDING';
    String? routeId = bus['routeId'] ?? bus['route']?['id'];
    bool seatBookingEnabled = bus['seatBookingEnabled'] == true;
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.9,
          minChildSize: 0.6,
          maxChildSize: 0.95,
          builder: (ctx, scrollController) => ListView(
            controller: scrollController,
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 24,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            ),
            children: [
              Text('Edit Bus',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _field('Plate number', plateCtrl),
              const SizedBox(height: 12),
              _dropdown(
                label: 'Type',
                value: type,
                values: const ['AC', 'NON_AC'],
                onChanged: (value) => setSheetState(() => type = value),
              ),
              const SizedBox(height: 12),
              _dropdown(
                label: 'Status',
                value: status,
                values: const ['PENDING', 'APPROVED', 'REJECTED'],
                onChanged: (value) => setSheetState(() => status = value),
              ),
              const SizedBox(height: 12),
              _routeDropdown(
                value: routeId,
                onChanged: (value) => setSheetState(() => routeId = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Seat booking enabled'),
                value: seatBookingEnabled,
                onChanged: (value) =>
                    setSheetState(() => seatBookingEnabled = value),
              ),
              _field('Time slots JSON', timeSlotsCtrl, lines: 2),
              const SizedBox(height: 12),
              _field('Seat plan JSON', seatPlanCtrl, lines: 3),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.save_outlined),
                label: const Text('Save Bus'),
                onPressed: isSaving
                    ? null
                    : () async {
                        if (plateCtrl.text.trim().isEmpty || routeId == null) {
                          _showMessage('Plate number and route are required');
                          return;
                        }
                        if (!_isValidJsonOrEmpty(timeSlotsCtrl.text, true) ||
                            !_isValidJsonOrEmpty(seatPlanCtrl.text, false)) {
                          _showMessage(
                              'Please enter valid JSON or leave it empty');
                          return;
                        }
                        setSheetState(() => isSaving = true);
                        try {
                          await _api.patch('/api/admin/buses/${bus['id']}', {
                            'plateNumber': plateCtrl.text.trim(),
                            'type': type,
                            'status': status,
                            'routeId': routeId,
                            'seatBookingEnabled': seatBookingEnabled,
                            'timeSlots': timeSlotsCtrl.text.trim(),
                            'seatPlanJson': seatPlanCtrl.text.trim(),
                          });
                          if (!mounted) return;
                          Navigator.pop(ctx);
                          _showMessage('Bus updated');
                          await _loadData();
                        } catch (e) {
                          setSheetState(() => isSaving = false);
                          _showMessage('Could not update bus: $e');
                        }
                      },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDriverEditSheet(dynamic driver) {
    final nameCtrl = TextEditingController(text: driver['name'] ?? '');
    final nicCtrl = TextEditingController(text: driver['nicNumber'] ?? '');
    final nicImageCtrl =
        TextEditingController(text: driver['nicImageUrl'] ?? '');
    final licenseCtrl =
        TextEditingController(text: driver['licenseImageUrl'] ?? '');
    String status = driver['status'] ?? 'PENDING';
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 24,
            right: 24,
            top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Edit Driver',
                    style: GoogleFonts.poppins(
                        fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                _field('Name', nameCtrl),
                const SizedBox(height: 12),
                _field('NIC number', nicCtrl),
                const SizedBox(height: 12),
                _field('NIC image URL', nicImageCtrl),
                const SizedBox(height: 12),
                _field('License image URL', licenseCtrl),
                const SizedBox(height: 12),
                _dropdown(
                  label: 'Status',
                  value: status,
                  values: const ['PENDING', 'APPROVED', 'REJECTED'],
                  onChanged: (value) => setSheetState(() => status = value),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: isSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined),
                    label: const Text('Save Driver'),
                    onPressed: isSaving
                        ? null
                        : () async {
                            if (nameCtrl.text.trim().isEmpty ||
                                nicCtrl.text.trim().isEmpty) {
                              _showMessage('Name and NIC are required');
                              return;
                            }
                            setSheetState(() => isSaving = true);
                            try {
                              await _api.patch(
                                '/api/admin/drivers/${driver['id']}',
                                {
                                  'name': nameCtrl.text.trim(),
                                  'nicNumber': nicCtrl.text.trim(),
                                  'nicImageUrl': nicImageCtrl.text.trim(),
                                  'licenseImageUrl': licenseCtrl.text.trim(),
                                  'status': status,
                                },
                              );
                              if (!mounted) return;
                              Navigator.pop(ctx);
                              _showMessage('Driver updated');
                              await _loadData();
                            } catch (e) {
                              setSheetState(() => isSaving = false);
                              _showMessage('Could not update driver: $e');
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool _isValidJsonOrEmpty(String value, bool mustBeList) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return true;
    try {
      final parsed = jsonDecode(trimmed);
      return !mustBeList || parsed is List;
    } catch (_) {
      return false;
    }
  }

  Widget _field(
    String label,
    TextEditingController controller, {
    int lines = 1,
    bool obscure = false,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      maxLines: obscure ? 1 : lines,
      obscureText: obscure,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: surfaceBlue,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> values,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: surfaceBlue,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
      items: values
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }

  Widget _routeDropdown({
    required String? value,
    required ValueChanged<String> onChanged,
  }) {
    final routeIds = _routes.map((route) => route['id']?.toString()).toSet();
    final safeValue = routeIds.contains(value) ? value : null;

    return DropdownButtonFormField<String>(
      value: safeValue,
      decoration: InputDecoration(
        labelText: 'Route',
        filled: true,
        fillColor: surfaceBlue,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
      items: _routes
          .map(
            (route) => DropdownMenuItem<String>(
              value: route['id'],
              child: Text('${route['routeNumber']} - ${route['name']}'),
            ),
          )
          .toList(),
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }

  Widget _statusChip(String status) {
    final color = status == 'APPROVED'
        ? successGreen
        : status == 'REJECTED'
            ? sosRed
            : warningAmber;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(status,
          style: GoogleFonts.inter(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _buildBusCard(dynamic bus) {
    final route = bus['route'];
    final counts = bus['_count'] ?? {};
    return _managementCard(
      title: bus['plateNumber'] ?? 'Unknown Bus',
      subtitle:
          '${bus['type']} | ${route?['routeNumber'] ?? '-'} ${route?['name'] ?? ''}',
      status: _statusLabel(bus['status']),
      meta:
          '${counts['assignments'] ?? 0} drivers | ${counts['tripSessions'] ?? 0} trips | ${counts['seatBookings'] ?? 0} bookings',
      actions: [
        IconButton(
          tooltip: 'Edit bus',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _showBusEditSheet(bus),
        ),
        IconButton(
          tooltip: 'Change password',
          icon: const Icon(Icons.lock_reset),
          onPressed: () => _showBusPasswordSheet(bus),
        ),
        IconButton(
          tooltip: 'Remove bus',
          color: sosRed,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _deleteBus(bus),
        ),
      ],
    );
  }

  Widget _buildDriverCard(dynamic driver) {
    final owner = driver['busOwner'];
    final counts = driver['_count'] ?? {};
    return _managementCard(
      title: driver['name'] ?? 'Unknown Driver',
      subtitle: 'NIC ${driver['nicNumber']} | Owner: ${owner?['name'] ?? '-'}',
      status: _statusLabel(driver['status']),
      meta:
          '${counts['assignments'] ?? 0} assigned buses | ${counts['tripSessions'] ?? 0} trips',
      actions: [
        IconButton(
          tooltip: 'Edit driver',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _showDriverEditSheet(driver),
        ),
        IconButton(
          tooltip: 'Change PIN',
          icon: const Icon(Icons.pin),
          onPressed: () => _showDriverPinSheet(driver),
        ),
        IconButton(
          tooltip: 'Remove driver',
          color: sosRed,
          icon: const Icon(Icons.delete_outline),
          onPressed: () => _deleteDriver(driver),
        ),
      ],
    );
  }

  Widget _managementCard({
    required String title,
    required String subtitle,
    required String status,
    required String meta,
    required List<Widget> actions,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: GoogleFonts.poppins(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: textDark)),
              ),
              _statusChip(status),
            ],
          ),
          const SizedBox(height: 6),
          Text(subtitle,
              style: GoogleFonts.inter(fontSize: 13, color: textMuted)),
          const SizedBox(height: 4),
          Text(meta, style: GoogleFonts.inter(fontSize: 12, color: textMuted)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: actions),
        ],
      ),
    );
  }

  Widget _emptyState(String text) {
    return Center(
      child: Text(text, style: GoogleFonts.inter(color: textMuted)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: PortalAppBar(title: 'Fleet Management'),
      body: Column(
        children: [
          Material(
            color: bgWhite,
            child: TabBar(
              controller: _tabController,
              labelColor: primaryBlue,
              unselectedLabelColor: textMuted,
              indicatorColor: primaryBlue,
              tabs: const [
                Tab(icon: Icon(Icons.directions_bus), text: 'Buses'),
                Tab(icon: Icon(Icons.badge_outlined), text: 'Drivers'),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadData,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buses.isEmpty
                            ? _emptyState('No buses found')
                            : ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: _buses.length,
                                itemBuilder: (ctx, i) =>
                                    _buildBusCard(_buses[i]),
                              ),
                        _drivers.isEmpty
                            ? _emptyState('No drivers found')
                            : ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: _drivers.length,
                                itemBuilder: (ctx, i) =>
                                    _buildDriverCard(_drivers[i]),
                              ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
