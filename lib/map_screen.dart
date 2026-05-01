import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'dormitory_detail_screen.dart';
import 'navbar.dart';
import 'constants.dart';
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
      double lat = double.tryParse(data['Dormitory_lat']?.toString() ?? '0') ?? 0;
      double lng = double.tryParse(data['Dormitory_lng']?.toString() ?? '0') ?? 0;
      String name = data['Dormitory_name'] ?? 'Dormitory';

      if (lat != 0 && lng != 0) {
        _markers.add(
          Marker(
            markerId: MarkerId(doc.id),
            position: LatLng(lat, lng),
            infoWindow: InfoTitle(name: name, docId: doc.id, lat: lat, lng: lng),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
            onTap: () {
               // Optional: Show detail card or navigate
            }
          ),
        );
      }
    }
    if (mounted) setState(() {});
  }

  // Helper method to create InfoWindow manually if needed, but standard Marker.infoWindow is used here
  // Customizing InfoWindow requires more complex logic, so we keep it simple for now.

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

// Simple Helper to handle InfoWindow tapping (limited in standard GoogleMap marker)
class InfoTitle extends InfoWindow {
  InfoTitle({required String name, required String docId, required double lat, required double lng}) 
    : super(
        title: name,
        snippet: 'กดเพื่อดูรายละเอียด', // Still hardcoded in standard snippet, better to use a custom panel
      );
}
