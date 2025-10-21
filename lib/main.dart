import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(MaterialApp(home: BleScannerPage()));
}

class BleScannerPage extends StatefulWidget {
  @override
  _BleScannerPageState createState() => _BleScannerPageState();
}

class _BleScannerPageState extends State<BleScannerPage> {
  List<ScanResult> scanResults = [];
  bool isScanning = false;
  String scanStatus = 'Tap Start Scan';

  @override
  void initState() {
    super.initState();
    _initBluetooth();
  }

  Future<void> _initBluetooth() async {
    // Listen to Bluetooth state
    FlutterBluePlus.adapterState.listen((state) {
      print("Bluetooth adapter state: $state");
      if (state == BluetoothAdapterState.on) {
        setState(() {
          scanStatus = 'Bluetooth is ON';
        });
      } else {
        setState(() {
          scanStatus = 'Please enable Bluetooth';
        });
      }
    });
  }

  Future<bool> _checkPermissions() async {
    // For Android 12+ (API 31+), we need different permissions
    if (await Permission.bluetoothScan.request().isGranted &&
        await Permission.bluetoothConnect.request().isGranted) {
      // For Android 10+, location might still be needed for scanning
      if (await Permission.locationWhenInUse.request().isGranted) {
        return true;
      }
    }

    // If permissions denied, show dialog
    _showPermissionDialog();
    return false;
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text("Permissions Required"),
        content: Text(
          "This app needs Bluetooth and Location permissions to scan for BLE devices.",
        ),
        actions: [
          TextButton(
            onPressed: () => openAppSettings(),
            child: Text("Open Settings"),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text("Cancel"),
          ),
        ],
      ),
    );
  }

  void startScan() async {
    // Check if permissions are granted
    if (!await _checkPermissions()) {
      return;
    }

    // Check Bluetooth state
    BluetoothAdapterState state = await FlutterBluePlus.adapterState.first;
    if (state != BluetoothAdapterState.on) {
      setState(() {
        scanStatus = 'Please enable Bluetooth first';
      });
      return;
    }

    setState(() {
      scanResults.clear();
      isScanning = true;
      scanStatus = 'Scanning...';
    });

    try {
      // Configure scan settings for better compatibility
      FlutterBluePlus.startScan(
        timeout: Duration(seconds: 10),
        androidUsesFineLocation: true, // Important for some devices
      );

      // Listen to scan results with error handling
      var subscription = FlutterBluePlus.scanResults.listen(
        (results) {
          if (mounted) {
            setState(() {
              scanResults = results;

              // Filter out duplicates and log found devices
              scanResults = _removeDuplicates(scanResults);

              if (scanResults.isNotEmpty) {
                scanStatus = 'Found ${scanResults.length} devices';
              }
            });
          }
        },
        onError: (error) {
          print("Scan error: $error");
          if (mounted) {
            setState(() {
              scanStatus = 'Scan error: $error';
            });
          }
        },
      );

      // Auto stop after 10 seconds
      Future.delayed(Duration(seconds: 10), () {
        if (isScanning) {
          stopScan();
        }
      });
    } catch (e) {
      print("Start scan error: $e");
      setState(() {
        scanStatus = 'Failed to start scan: $e';
        isScanning = false;
      });
    }
  }

  List<ScanResult> _removeDuplicates(List<ScanResult> results) {
    Map<String, ScanResult> uniqueDevices = {};
    for (var result in results) {
      uniqueDevices[result.device.remoteId.str] = result;
    }
    return uniqueDevices.values.toList();
  }

  void stopScan() {
    try {
      FlutterBluePlus.stopScan();
      setState(() {
        isScanning = false;
        scanStatus = 'Scan stopped. Found ${scanResults.length} devices';
      });
    } catch (e) {
      print("Stop scan error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text("BLE Scanner")),
      body: Column(
        children: [
          // Status indicator
          Container(
            padding: EdgeInsets.all(16),
            child: Text(
              scanStatus,
              style: TextStyle(fontSize: 16, color: Colors.grey[700]),
            ),
          ),

          // Control buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              ElevatedButton(
                onPressed: isScanning ? null : startScan,
                child: Text('Start Scan'),
              ),
              ElevatedButton(
                onPressed: isScanning ? stopScan : null,
                child: Text('Stop Scan'),
              ),
            ],
          ),

          // Results count
          Padding(
            padding: EdgeInsets.all(8.0),
            child: Text(
              'Devices found: ${scanResults.length}',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),

          // Results list
          Expanded(
            child: scanResults.isEmpty
                ? Center(
                    child: Text(
                      'No devices found',
                      style: TextStyle(fontSize: 18, color: Colors.grey),
                    ),
                  )
                : ListView.builder(
                    itemCount: scanResults.length,
                    itemBuilder: (context, index) {
                      final result = scanResults[index];
                      return Card(
                        margin: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: ListTile(
                          title: Text(
                            result.device.platformName.isNotEmpty
                                ? result.device.platformName
                                : "Unknown Device",
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("MAC: ${result.device.remoteId}"),
                              if (result
                                  .advertisementData
                                  .serviceUuids
                                  .isNotEmpty)
                                Text(
                                  "Services: ${result.advertisementData.serviceUuids.length}",
                                ),
                            ],
                          ),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text("RSSI: ${result.rssi}"),
                              if (result.advertisementData.txPowerLevel != null)
                                Text(
                                  "Tx: ${result.advertisementData.txPowerLevel}",
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
