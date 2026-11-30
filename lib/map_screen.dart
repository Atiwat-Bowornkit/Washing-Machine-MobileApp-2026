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
        final markerIcon = await _getCustomMarker(name);

        _markers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(lat, lng),
            icon: markerIcon,
            onTap: () {
              _showDormitoryDetail(data, doc.id);
            }
          ),
        );
      }
    }
    if (mounted) setState(() {});
  }

  // 🎨 Function to create a beautiful marker with text
  Future<BitmapDescriptor> _getCustomMarker(String title) async {
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);
    
    const double width = 300.0;
    const double height = 120.0;
    const double radius = 20.0;
    
    // Draw Background Label (Rounded Rect)
    final Paint paint = Paint()..color = AppConstants.primaryColor;
    final RRect rrect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(0, 0, width, 80),
      const Radius.circular(radius),
    );
    canvas.drawRRect(rrect, paint);

    // Draw triangle pointer at bottom
    final Path path = Path();
    path.moveTo(width / 2 - 15, 80);
    path.lineTo(width / 2, 105);
    path.lineTo(width / 2 + 15, 80);
    path.close();
    canvas.drawPath(path, paint);

    // Add Text (Dormitory Name)
    final TextPainter textPainter = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      maxLines: 1,
      ellipsis: '...',
    );
    
    textPainter.text = TextSpan(
      text: title,
      style: const TextStyle(
        fontFamily: AppConstants.fontFamily,
        fontSize: 32.0,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    );
    
    textPainter.layout(minWidth: 0, maxWidth: width - 40);
    textPainter.paint(
      canvas,
      Offset((width - textPainter.width) / 2, (80 - textPainter.height) / 2),
    );

    final ui.Image image = await pictureRecorder.endRecording().toImage(width.toInt(), height.toInt());
    final ByteData? byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(byteData!.buffer.asUint8List(), bitmapScaling: MapBitmapScaling.none);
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
      builder: (context) => Container(
        margin: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 20, offset: const Offset(0, -5))
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              children: [
                Hero(
                  tag: 'dorm_image_$docId',
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: imageUrl.isNotEmpty
                          ? CachedNetworkImage(imageUrl: imageUrl, fit: BoxFit.cover)
                          : Container(color: AppConstants.primaryTextOf(context).withValues(alpha: 0.1), child: const Icon(Icons.domain, size: 50, color: Colors.grey)),
                    ),
                  ),
                ),
                Positioned(
                  top: 15, right: 15,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: CircleAvatar(
                      backgroundColor: Colors.black.withValues(alpha: 0.3),
                      radius: 15,
                      child: const Icon(Icons.close, color: Colors.white, size: 18),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: -0.5)),
                  const SizedBox(height: 8),
                  if (distanceText.isNotEmpty)
                    Row(
                      children: [
                        Icon(Icons.location_on_rounded, size: 16, color: AppConstants.primaryTextOf(context)),
                        const SizedBox(width: 4),
                        Text(distanceText, style: TextStyle(color: Colors.grey.shade600, fontSize: 14)),
                      ],
                    ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppConstants.primaryOf(context),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      onPressed: () {
                        Navigator.pop(context);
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
                      child: Text(
                        appProvider.translate('ดูรายละเอียดเครื่องซักผ้า', 'View Washing Machines'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
