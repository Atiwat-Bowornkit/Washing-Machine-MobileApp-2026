import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'dormitory_detail_screen.dart';
import 'navbar.dart';
import 'constants.dart';
import 'app_tokens.dart';
import 'app_buttons.dart';
import 'dorm_location.dart';
import 'app_provider.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  GoogleMapController? _mapController;
  Position? _currentPosition;
  final Set<Marker> _markers = {};

  @override
  void initState() {
    super.initState();
    _getUserLocation();
    _loadDormitoryMarkers();
  }

  Future<void> _getUserLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    Position position = await Geolocator.getCurrentPosition();
    if (mounted) {
      setState(() {
        _currentPosition = position;
      });
      _mapController?.animateCamera(CameraUpdate.newLatLng(
        LatLng(position.latitude, position.longitude),
      ));
    }
  }

  Future<void> _loadDormitoryMarkers() async {
    QuerySnapshot snapshot = await FirebaseFirestore.instance.collection(AppConstants.colDormitory).get();
    
    for (var doc in snapshot.docs) {
      var data = doc.data() as Map<String, dynamic>;
      final loc = DormLocation.fromDoc(data);
      double lat = loc.lat;
      double lng = loc.lng;
      String name = data['Dormitory_name'] ?? 'Dormitory';

      if (lat != 0 && lng != 0) {
        // Create custom marker icon with name
        final marker = await _getCustomMarker(name);

        _markers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(lat, lng),
            icon: marker.icon,
            anchor: marker.anchor,
            onTap: () {
              _showDormitoryDetail(data, doc.id);
            }
          ),
        );
      }
    }
    if (mounted) setState(() {});
  }

  // 🎨 หมุดหอพัก: ป้ายสีขาวมีวงกลมไอคอนเครื่องซักผ้า (กรมท่า) + ชื่อหอ + หางชี้ตำแหน่ง
  // วาดที่ 3 เท่าแล้วบอก imagePixelRatio เพื่อให้คมบนทุกหน้าจอ
  Future<({BitmapDescriptor icon, Offset anchor})> _getCustomMarker(String title) async {
    const double s = 3.0; // สเกลพิกเซล
    const double h = 40; // ความสูงป้าย
    const double badge = 28; // เส้นผ่านศูนย์กลางวงกลมไอคอน
    const double padL = 6;
    const double padR = 14;
    const double gap = 8;
    const double pointer = 9; // ความสูงหาง
    const double pad = 8; // พื้นที่เผื่อเงา
    const double maxText = 150;

    final textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
      text: TextSpan(
        text: title,
        style: const TextStyle(
          fontFamily: AppConstants.fontFamily,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.ink,
        ),
      ),
    )..layout(maxWidth: maxText);

    final double pillW = padL + badge + gap + textPainter.width + padR;
    final double totalW = pillW + pad * 2;
    final double totalH = h + pointer + pad * 2;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(s)
      ..translate(pad, pad);

    // รูปทรงป้าย + หาง (วาดเป็น path เดียวเพื่อให้เงาต่อเนื่อง)
    final shape = Path()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, pillW, h), const Radius.circular(h / 2)))
      ..moveTo(pillW / 2 - 8, h - 1)
      ..lineTo(pillW / 2, h + pointer)
      ..lineTo(pillW / 2 + 8, h - 1)
      ..close();
    canvas.drawShadow(shape, const Color(0x99000000), 4, true);
    canvas.drawPath(shape, Paint()..color = Colors.white);

    // วงกลมไอคอน
    const center = Offset(padL + badge / 2, h / 2);
    canvas.drawCircle(center, badge / 2, Paint()..color = AppColors.primary);
    final icon = Icons.local_laundry_service_rounded;
    final iconPainter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 17,
          color: Colors.white,
        ),
      ),
    )..layout();
    iconPainter.paint(canvas, center - Offset(iconPainter.width / 2, iconPainter.height / 2));

    // ชื่อหอ
    textPainter.paint(canvas, Offset(padL + badge + gap, (h - textPainter.height) / 2));

    final ui.Image image = await recorder.endRecording().toImage((totalW * s).ceil(), (totalH * s).ceil());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return (
      icon: BitmapDescriptor.bytes(byteData!.buffer.asUint8List(), imagePixelRatio: s),
      // ปลายหางอยู่ที่ pad + h + pointer จากด้านบน → ให้ตรงพิกัดหอพัก
      anchor: Offset(0.5, (pad + h + pointer) / totalH),
    );
  }

  void _showDormitoryDetail(Map<String, dynamic> data, String docId) {
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    String name = data['Dormitory_name'] ?? 'Unknown';
    String imageUrl = data['Dormitory_image_url'] ?? '';
    final loc = DormLocation.fromDoc(data);
    double lat = loc.lat;
    double lng = loc.lng;

    String distanceText = '';
    if (_currentPosition != null && lat != 0 && lng != 0) {
      double dist = Geolocator.distanceBetween(_currentPosition!.latitude, _currentPosition!.longitude, lat, lng);
      distanceText = appProvider.translate(
        'ประมาณ ${(dist / 1000).toStringAsFixed(1)} กม.',
        'About ${(dist / 1000).toStringAsFixed(1)} km'
      );
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final tk = sheetContext.sak;
        return Container(
          // เผื่อแถบนำทางของระบบด้านล่าง ไม่ให้การ์ดตกขอบจอ
          margin: EdgeInsets.fromLTRB(
            AppSpace.gutterOf(sheetContext),
            0,
            AppSpace.gutterOf(sheetContext),
            AppSpace.xl + MediaQuery.paddingOf(sheetContext).bottom,
          ),
          decoration: BoxDecoration(
            color: tk.surface,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: tk.isDark ? Border.all(color: tk.divider) : null,
            boxShadow: AppShadow.cardOf(sheetContext),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Hero(
                    tag: 'dorm_image_$docId',
                    child: ClipRRect(
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
                      child: SizedBox(
                        height: 150,
                        width: double.infinity,
                        child: imageUrl.isNotEmpty
                            ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover)
                            : Container(
                                color: tk.soft,
                                child: Icon(Icons.domain_rounded, size: 48, color: tk.primaryText),
                              ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: AppSpace.md,
                    right: AppSpace.md,
                    child: RoundIconButton(
                      icon: Icons.close_rounded,
                      tooltip: appProvider.translate('ปิด', 'Close'),
                      onPressed: () => Navigator.pop(sheetContext),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.xl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: AppText.h2.copyWith(color: tk.ink)),
                    if (distanceText.isNotEmpty) ...[
                      const SizedBox(height: AppSpace.sm),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: AppSpace.md, vertical: 6),
                        decoration: BoxDecoration(color: tk.soft, borderRadius: BorderRadius.circular(AppRadius.chip)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.near_me_rounded, size: 15, color: tk.primaryText),
                            const SizedBox(width: 6),
                            Text(distanceText, style: AppText.caption.copyWith(color: tk.primaryText)),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpace.xl),
                    PrimaryButton(
                      label: appProvider.translate('ดูรายละเอียดเครื่องซักผ้า', 'View Washing Machines'),
                      icon: Icons.local_laundry_service_rounded,
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => DormitoryDetailScreen(
                              dormName: name,
                              dormId: docId,
                              lat: lat,
                              lng: lng,
                              imageUrl: imageUrl,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          appProvider.translate('แผนที่หอพัก', 'Dormitory Map'), 
          style: const TextStyle(fontWeight: FontWeight.bold)
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: true,
      ),
      body: GoogleMap(
        initialCameraPosition: const CameraPosition(
          target: LatLng(13.7563, 100.5018), // Bangkok default
          zoom: 12,
        ),
        onMapCreated: (controller) => _mapController = controller,
        markers: _markers,
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        mapToolbarEnabled: true,
        zoomControlsEnabled: false,
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 1),
    );
  }
}
