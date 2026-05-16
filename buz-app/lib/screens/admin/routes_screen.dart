// Purpose: Builds the Routes screen for the admin area of the Flutter app.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../constants.dart';
import '../../services/api_service.dart';
import '../../widgets/portal_app_bar.dart';

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key});

  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends State<RoutesScreen> {
  final ApiService _api = ApiService();
  List<dynamic> _routes = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchRoutes();
  }

  Future<void> _fetchRoutes() async {
    setState(() => _isLoading = true);
    try {
      final res = await _api.get('/api/admin/routes');
      if (mounted) {
        setState(() {
          _routes = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddRouteSheet() {
    final numCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Add New Route',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _buildField('Route Number (e.g. 138)', numCtrl),
              const SizedBox(height: 12),
              _buildField('Route Name (e.g. Pettah - Maharagama)', nameCtrl),
              const SizedBox(height: 12),
              _buildField('Description', descCtrl, lines: 2),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: isSaving
                      ? null
                      : () async {
                          if (numCtrl.text.isEmpty || nameCtrl.text.isEmpty) {
                            return;
                          }
                          setS(() => isSaving = true);
                          try {
                            await _api.post('/api/admin/routes', {
                              'routeNumber': numCtrl.text,
                              'name': nameCtrl.text,
                              'description': descCtrl.text,
                            });
                            if (mounted) {
                              Navigator.pop(ctx);
                              _fetchRoutes();
                            }
                          } catch (e) {
                            setS(() => isSaving = false);
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  child: isSaving
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text('CREATE ROUTE',
                          style: GoogleFonts.inter(
                              color: Colors.white,
                              fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController ctrl,
      {int lines = 1}) {
    return TextField(
      controller: ctrl,
      maxLines: lines,
      keyboardType: label.contains('price') || label.contains('surcharge')
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.inter(fontSize: 13, color: textMuted),
        filled: true,
        fillColor: surfaceBlue,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  String _money(dynamic value) {
    final amount = value is num ? value : num.tryParse(value.toString()) ?? 0;
    return amount.toStringAsFixed(0);
  }

  Future<void> _showEditFareSheet(dynamic fare, VoidCallback onSaved) async {
    final baseCtrl = TextEditingController(text: _money(fare['basePrice']));
    final acCtrl = TextEditingController(text: _money(fare['acSurcharge']));
    bool isSaving = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
            left: 24,
            right: 24,
            top: 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Edit Fare',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('${fare['fromStop']['name']} -> ${fare['toStop']['name']}',
                  style: GoogleFonts.inter(color: textMuted)),
              const SizedBox(height: 16),
              _buildField('Base price (LKR)', baseCtrl),
              const SizedBox(height: 12),
              _buildField('AC surcharge (LKR)', acCtrl),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: isSaving
                      ? null
                      : () async {
                          final basePrice =
                              double.tryParse(baseCtrl.text.trim());
                          final acSurcharge =
                              double.tryParse(acCtrl.text.trim());
                          if (basePrice == null ||
                              acSurcharge == null ||
                              basePrice < 0 ||
                              acSurcharge < 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content:
                                      Text('Enter valid non-negative prices')),
                            );
                            return;
                          }
                          setS(() => isSaving = true);
                          try {
                            await _api.patch('/api/admin/fares/${fare['id']}', {
                              'basePrice': basePrice,
                              'acSurcharge': acSurcharge,
                            });
                            if (!mounted) return;
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Fare updated')),
                            );
                            onSaved();
                          } catch (e) {
                            setS(() => isSaving = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Could not update fare: $e')),
                            );
                          }
                        },
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.save_outlined),
                  label: const Text('SAVE FARE'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFares(dynamic route) async {
    int reloadKey = 0;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          padding: const EdgeInsets.all(24),
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(
            children: [
              Text('Fares: ${route['routeNumber']}',
                  style: GoogleFonts.poppins(
                      fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Expanded(
                child: FutureBuilder<dynamic>(
                  key: ValueKey(reloadKey),
                  future: _api.get('/api/admin/routes/${route['id']}/fares'),
                  builder: (ctx, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (!snap.hasData || (snap.data as List).isEmpty) {
                      return const Center(child: Text('No fares configured'));
                    }

                    final fares = snap.data as List;
                    return ListView.builder(
                      itemCount: fares.length,
                      itemBuilder: (ctx, i) {
                        final f = fares[i];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: surfaceBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${f['fromStop']['name']} -> ${f['toStop']['name']}',
                                  style: GoogleFonts.inter(fontSize: 13),
                                ),
                              ),
                              Text(
                                'LKR ${_money(f['basePrice'])} (+AC: ${_money(f['acSurcharge'])})',
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: successGreen,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit fare',
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                color: primaryBlue,
                                onPressed: () => _showEditFareSheet(
                                  f,
                                  () => setSheetState(() => reloadKey++),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: surfaceBlue,
      appBar: PortalAppBar(title: 'Routes & Fares'),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _routes.length,
              itemBuilder: (ctx, i) => _buildRouteCard(_routes[i]),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddRouteSheet,
        backgroundColor: primaryBlue,
        child: const Icon(Icons.add, color: Colors.white),
      ),
    );
  }

  Widget _buildRouteCard(dynamic route) {
    final stops = (route['stops'] as List? ?? []);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: bgWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ExpansionTile(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: primaryBlue,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(route['routeNumber'],
                  style: GoogleFonts.inter(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(route['name'],
                  style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold, fontSize: 15)),
            ),
          ],
        ),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('STOPS',
              style: GoogleFonts.inter(
                  fontWeight: FontWeight.bold,
                  color: textMuted,
                  fontSize: 12,
                  letterSpacing: 1)),
          const SizedBox(height: 8),
          ...stops.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 10,
                    backgroundColor: surfaceBlue,
                    child: Text(s['sequence'].toString(),
                        style: TextStyle(fontSize: 10, color: textMuted)),
                  ),
                  const SizedBox(width: 10),
                  Text(s['name'], style: GoogleFonts.inter(fontSize: 14)),
                ],
              ),
            ),
          ),
          const Divider(height: 24),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showFares(route),
              icon: const Icon(Icons.payments_outlined, size: 16),
              label: const Text('VIEW / EDIT FARES'),
              style: OutlinedButton.styleFrom(
                foregroundColor: primaryBlue,
                side: const BorderSide(color: primaryBlue),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
