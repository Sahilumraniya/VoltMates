import 'dart:convert';
import 'dart:async';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logger/logger.dart';
import 'package:geolocator/geolocator.dart';
import 'call_service.dart';

class EvTelemetry {
  final int speed; // KM/H
  final int range; // KM
  final int soc;   // %
  final bool isReady;
  final String rawHex;

  EvTelemetry({
    required this.speed,
    required this.range,
    required this.soc,
    required this.isReady,
    required this.rawHex,
  });

  factory EvTelemetry.empty() => EvTelemetry(speed: 0, range: 0, soc: 0, isReady: false, rawHex: "");
}

final logger = Logger(printer: PrettyPrinter(methodCount: 0));

final bleServiceProvider = Provider<BleService>((ref) {
  return BleService();
});

class BleService {
  BluetoothDevice? connectedDevice;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  StreamSubscription<List<int>>? _controlSubscription;
  Timer? _controlPollingTimer;
  Timer? _mockTelemetryTimer;
  StreamSubscription? _navLocationSubscription;

  // Track last known control bytes to detect changes (Official logic)
  List<int>? _lastControlData;

  final StreamController<bool> _connectionStateController = StreamController<bool>.broadcast();
  Stream<bool> get connectionStream => _connectionStateController.stream;

  final StreamController<List<ScanResult>> _scanResultsController = StreamController<List<ScanResult>>.broadcast();
  Stream<List<ScanResult>> get scanResultsStream => _scanResultsController.stream;

  final StreamController<EvTelemetry> _telemetryController = StreamController<EvTelemetry>.broadcast();
  Stream<EvTelemetry> get telemetryStream => _telemetryController.stream;
  
  static const String chetakServiceUuid = "0010676e-6972-6565-6e69-676e4543544f";

  Future<void> startScan() async {
    if (await FlutterBluePlus.isSupported == false) return;
    
    await _scanSubscription?.cancel();
    _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      final chetakDevices = results.where((r) {
        // Robust filtering: Check both OS name and Advertised Local Name
        final name = r.device.platformName.isNotEmpty 
            ? r.device.platformName 
            : r.advertisementData.advName;
        
        final matchesName = name.toLowerCase().contains('chetak');
        
        // Also check if the Chetak Service UUID is in the advertising data
        final matchesUuid = r.advertisementData.serviceUuids.any((uuid) => 
            uuid.toString().toLowerCase() == chetakServiceUuid.toLowerCase());
        
        if (matchesName || matchesUuid) {
          logger.d("🔍 FOUND CHETAK DEVICE: ${name.isEmpty ? 'Unknown' : name} (${r.device.remoteId})");
        }
        
        return matchesName || matchesUuid;
      }).toList();
      _scanResultsController.add(chetakDevices);
    });

    await FlutterBluePlus.startScan(timeout: const Duration(seconds: 15));
  }

  Future<void> stopScan() async => await FlutterBluePlus.stopScan();

  Future<bool> connectToDevice(BluetoothDevice device) async {
    await stopScan();
    connectedDevice = device;
    try {
      await device.connect(license: License.free);
      _connectionStateController.add(true);
      
      // Discover services and subscribe to Control Notifications (0a)
      List<BluetoothService> services = await device.discoverServices();
      for (var service in services) {
        if (service.uuid.toString().toLowerCase() == chetakServiceUuid.toLowerCase()) {
          logger.i("🔋 Found Chetak Service: ${service.uuid}");
          for (var char in service.characteristics) {
             logger.d("🔌 Found Characteristic: ${char.uuid}");
            // Char 0a = CONTROL_CHAR (EV -> Phone)
            if (char.uuid.toString().toLowerCase().startsWith("0a")) {
              logger.i("🔔 SUBSCRIBING AND POLLING EV CONTROLS (0a)...");
              await char.setNotifyValue(true);
              // Listen for notifications if they happen
              _controlSubscription = char.onValueReceived.listen((data) {
                _handleEvControl(data);
              });
              // Start polling manually as the official app does
              _startControlPolling(char);
            }
          }
        }
      }
      return true;
    } catch (e) {
      logger.e("CONNECTION ERROR: $e");
      _connectionStateController.add(false);
      return false;
    }
  }

  void _handleEvControl(List<int> data) {
    if (data.length < 20) return;
    logger.d("🎮 EV DATA RECEIVED (Characteristic 0a): $data");
    
    // Initialize if null to establish a baseline, avoiding false triggers on first read
    if (_lastControlData == null) {
      logger.i("📡 INITIAL EV CONTROL STATE: $data");
      _lastControlData = List.from(data);
      return;
    }
    
    // Official Logic from Controls.java:
    // Any change in data[1] = Call Accept (often an incrementing counter)
    // Any change in data[2] = Call Reject
    
    if (data[1] != _lastControlData![1]) {
      logger.i("✅ EV COMMAND: ACCEPT CALL (Value changed: ${_lastControlData![1]} -> ${data[1]})");
      CallService.acceptCall();
    }
    if (data[2] != _lastControlData![2]) {
      logger.i("❌ EV COMMAND: REJECT/END CALL (Value changed: ${_lastControlData![2]} -> ${data[2]})");
      CallService.rejectCall();
      stopCallNotification();
    }
    if (data[6] != _lastControlData![6]) {
      logger.d("🎵 EV COMMAND: PLAY/RESUME (Value changed: ${_lastControlData![6]} -> ${data[6]})");
    }
    if (data[7] != _lastControlData![7]) {
      logger.d("🎵 EV COMMAND: PAUSE (Value changed: ${_lastControlData![7]} -> ${data[7]})");
    }

    // --- EXPERIMENTAL TELEMETRY PARSING (Characteristic 0a) ---
    // Note: Official app uses 0a for controls. We guess speed/range/soc are in the unused bytes.
    // data[16] and data[17] are often used for Speed (16-bit) or Range in many platforms.
    // For now, let's log them to help the user identify:
    
    // Guess: byte 14 = speed, byte 16 = SOC, byte 18 = Range
    int guessedSpeed = data.length > 14 ? data[14] : 0;
    int guessedSoc = data.length > 16 ? data[16] : 0;
    int guessedRange = data.length > 18 ? data[18] : 0;

    _telemetryController.add(EvTelemetry(
      speed: guessedSpeed,
      soc: guessedSoc,
      range: guessedRange,
      isReady: true,
      rawHex: data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' '),
    ));
    
    _lastControlData = List.from(data);
  }

  void _startControlPolling(BluetoothCharacteristic char) {
    _controlPollingTimer?.cancel();
    _controlPollingTimer = Timer.periodic(const Duration(seconds: 1), (timer) async {
      if (connectedDevice == null) {
        timer.cancel();
        return;
      }
      try {
        final data = await char.read();
        if (data.isNotEmpty) {
          _handleEvControl(data);
        }
      } catch (e) {
        // Silently fail if characteristic is not readable right now
      }
    });
  }

  void startMockTelemetry() {
    _mockTelemetryTimer?.cancel();
    int mockSpeed = 0;
    bool increasing = true;
    
    _mockTelemetryTimer = Timer.periodic(const Duration(milliseconds: 500), (timer) {
      if (increasing) {
        mockSpeed += 2;
        if (mockSpeed >= 80) increasing = false;
      } else {
        mockSpeed -= 2;
        if (mockSpeed <= 0) increasing = true;
      }

      _telemetryController.add(EvTelemetry(
        speed: mockSpeed,
        soc: 75,
        range: 64,
        isReady: true,
        rawHex: "MOCK DATA: $mockSpeed KM/H",
      ));
    });
    
    // Also notify that we are "connected" for the UI to glow
    _connectionStateController.add(true);
    connectedDevice = null; // Mark as null so real commands don't fire
  }

  void stopMockTelemetry() {
    _mockTelemetryTimer?.cancel();
  }

  Future<void> disconnect() async {
    if (connectedDevice != null) {
      await connectedDevice!.disconnect();
      connectedDevice = null;
    }
    _controlPollingTimer?.cancel();
    await _controlSubscription?.cancel();
    await _scanSubscription?.cancel();
    await _navLocationSubscription?.cancel();
    _connectionStateController.add(false);
  }

  Future<void> sendAlertData(List<int> data) async {
    await _writeToCharacteristic(0x04, data, length: 44);
  }

  /// Official Chetak Phone Status Update (Characteristic 02)
  /// structure: [1] = (Battery << 3) | CallState, [18] = CallActive, [20-49] = CallerName
  Future<void> showIncomingCall(String name, String number) async {
    // Fallback for empty or "Unknown" names
    String displayName = name;
    if (displayName.isEmpty || displayName.toLowerCase() == "unknown") {
      displayName = number.isNotEmpty && number.toLowerCase() != "unknown" 
          ? number 
          : "Incoming Call";
    }

    List<int> payload = List.filled(89, 0);
    payload[0] = 0xF5; 
    payload[1] = 0x01 | (0x04 << 3); // Incoming | Battery High
    payload[2] = 0x04 | (0x0F << 3); // Signal | Dummy Birthday
    payload[18] = 1; // Active
    
    List<int> nameBytes = utf8.encode(displayName);
    int nameLen = nameBytes.length > 30 ? 30 : nameBytes.length;
    payload[19] = nameLen;
    for (int i = 0; i < nameLen; i++) {
      payload[20 + i] = nameBytes[i];
    }
    payload[54] = (DateTime.now().second) % 255; // Heartbeat
    logger.i("📞 SENDING CALL NOTIFICATION TO 02: $displayName");
    await _writeToCharacteristic(0x02, payload, length: 89);
  }

  Future<void> stopCallNotification() async {
    List<int> payload = List.filled(89, 0);
    payload[0] = 0xF5;
    payload[1] = 0x00 | (0x04 << 3); // No call
    payload[18] = 0;
    logger.i("🔇 CLEARING CALL NOTIFICATION");
    await _writeToCharacteristic(0x02, payload, length: 89);
  }

  /// Official Chetak Turn-by-Turn Navigation (Characteristic 01)
  /// Structure: [0] = Status/Units, [1] = TurnID, [2-3] = Distance, [11-42] = Street
  Future<void> sendNavigationInstruction(int turnId, int distanceInMeters) async {
    List<int> payload = List.filled(49, 0);
    payload[0] = 1; // Active
    payload[1] = turnId; 
    payload[2] = (distanceInMeters >> 8) & 0xFF;
    payload[3] = distanceInMeters & 0xFF;

    String street = "VoltMate Nav";
    List<int> streetBytes = ascii.encode(street);
    int streetLen = streetBytes.length > 31 ? 31 : streetBytes.length;
    payload[10] = streetLen;
    for (int i = 0; i < streetLen; i++) {
      payload[11 + i] = streetBytes[i];
    }

    await _writeToCharacteristic(0x01, payload, length: 49);
  }

  /// Enables real-world navigation streaming to the EV dashboard
  void startRealWorldNavigation(Stream<Position> positionStream, double destLat, double destLng) {
    logger.i("🗺️ LIVE NAV STARTED TO: $destLat, $destLng");
    _navLocationSubscription?.cancel();
    _navLocationSubscription = positionStream.listen((position) {
      double distance = Geolocator.distanceBetween(
        position.latitude, position.longitude, destLat, destLng);
      
      // Update EV dashboard distance in real-time
      // Defaulting to "Straight" turn ID 71
      sendNavigationInstruction(71, distance.round());
    });
  }

  void stopRealWorldNavigation() {
    logger.i("🛑 LIVE NAV STOPPED");
    _navLocationSubscription?.cancel();
    _navLocationSubscription = null;
    sendNavigationInstruction(72, 0); // "Arrived" ID 72
  }

  Future<void> _writeToCharacteristic(int hexId, List<int> data, {int length = 20}) async {
    if (connectedDevice == null) return;
    try {
      List<BluetoothService> services = await connectedDevice!.discoverServices();
      final hexStr = hexId.toRadixString(16).padLeft(2, '0');
      for (var service in services) {
        if (service.uuid.toString().toLowerCase() == chetakServiceUuid.toLowerCase()) {
          for (var char in service.characteristics) {
            if (char.uuid.toString().toLowerCase().startsWith(hexStr)) {
              List<int> payload = List.from(data);
              if (payload.length < length) {
                payload.addAll(List.filled(length - payload.length, 0));
              } else if (payload.length > length) {
                payload = payload.sublist(0, length);
              }
              await char.write(payload, withoutResponse: char.properties.writeWithoutResponse);
              return;
            }
          }
        }
      }
    } catch (e) {
      logger.e("TX ERROR: $e");
    }
  }
}
