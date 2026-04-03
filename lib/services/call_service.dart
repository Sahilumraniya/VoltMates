import 'package:permission_handler/permission_handler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'ble_service.dart';

class CallService {
  static const _channel = MethodChannel('com.voltmate/call');
  static const _eventChannel = EventChannel('com.voltmate/call_stream');
  final BleService _bleService;
  bool _isNotifying = false;
  bool isEnabled = true;

  CallService(this._bleService);

  bool _isListening = false;

  void startListening() {
    if (_isListening) return;
    _isListening = true;
    logger.i("📞 CallService: Starting native listener...");
    
    _eventChannel.receiveBroadcastStream().listen((data) async {
      final String state = data['state'] ?? "UNKNOWN";
      final String number = data['number']?.trim() ?? "";
      
      logger.d("📞 Native call event: state=$state, number='$number'");
      
      if (state == "RINGING") {
        if (!_isNotifying && isEnabled) {
          _isNotifying = true;
          String displayName = "Incoming Call";
          
          if (number.isNotEmpty && number.toLowerCase() != "unknown" && number.toLowerCase() != "private") {
            displayName = await _resolveContactName(number);
          } else {
             // Fallback: Check Call Log for the most recent entry if number is masked
             logger.i("🕵️ Number is masked. Attempting to fetch from Call Log...");
             final lastNumber = await _fetchLastIncomingNumberFromLog();
             if (lastNumber != null && lastNumber.isNotEmpty) {
               logger.i("🎯 Found number in Call Log: $lastNumber");
               displayName = await _resolveContactName(lastNumber);
             } else {
               displayName = number.isEmpty ? "Private Number" : number;
             }
          }
          
          logger.i("📞 [FINAL] Incoming Name: $displayName, Original Number: $number");
          _bleService.showIncomingCall(displayName, number.isNotEmpty ? number : "Private"); 
        }
      } else if (state == "OFFHOOK" || state == "IDLE") {
        if (_isNotifying) {
          _isNotifying = false;
          logger.i("📞 Call ended/started (Native). Stopping EV notification.");
          _bleService.stopCallNotification();
        }
      }
    }, onError: (err) {
      logger.e("❌ Error in native call stream: $err");
    });
  }

  // Cache to avoid refetching all contacts during a single call session (PhoneState emits multiple times)
  final Map<String, String> _contactCache = {};

  Future<String> _resolveContactName(String number) async {
    logger.i("🔍 Starting contact resolution for: $number");
    try {
      if (number.isEmpty || number.toLowerCase() == "unknown" || number.toLowerCase() == "private") {
        return "Incoming Call";
      }

      // Check cache first
      if (_contactCache.containsKey(number)) {
        return _contactCache[number]!;
      }
      
      if (await Permission.contacts.isGranted) {
        // Basic normalization for matching (last 10 digits to handle country codes consistently)
        final normalizedTarget = number.replaceAll(RegExp(r'\D'), '');
        final targetMatchSuffix = normalizedTarget.length >= 10 
            ? normalizedTarget.substring(normalizedTarget.length - 10) 
            : normalizedTarget;

        if (targetMatchSuffix.length < 7) return number;

        final contacts = await FlutterContacts.getContacts(withProperties: true, withThumbnail: false, sorted: false);
        logger.d("📇 Searching through ${contacts.length} contacts for suffix: $targetMatchSuffix");
        
        for (final contact in contacts) {
          for (final phone in contact.phones) {
            final normalizedPhone = phone.number.replaceAll(RegExp(r'\D'), '');
            final phoneMatchSuffix = normalizedPhone.length >= 10 
                ? normalizedPhone.substring(normalizedPhone.length - 10) 
                : normalizedPhone;
            
            // Log matches for debugging
            if (phoneMatchSuffix == targetMatchSuffix) {
              logger.i("✨ CONTACT MATCH FOUND: ${contact.displayName} for number $number");
              _contactCache[number] = contact.displayName;
              return contact.displayName;
            }
          }
        }
        logger.w("⚠️ No contact match found for suffix: $targetMatchSuffix");
      } else {
        logger.e("🚫 Contact permission NOT GRANTED during resolution.");
      }
    } catch (e) {
      logger.e("❌ Error resolving contact: $e");
    }
    return number;
  }

  /// Queries the Android Call Log for the most recent incoming call
  /// Requires READ_CALL_LOG permission
  Future<String?> _fetchLastIncomingNumberFromLog() async {
     try {
       // On some devices, the Call Log entry is written only AFTER the ringing starts.
       // We wait 2 seconds to ensure the system has updated the log database.
       await Future.delayed(const Duration(milliseconds: 2000));
       
       final String? lastCall = await _channel.invokeMethod('getLastIncomingCall');
       return lastCall;
     } catch (e) {
       logger.e("❌ Failed to fetch from call log: $e");
       return null;
     }
  }

  static Future<void> acceptCall() async {
    try {
      logger.i("📞 Native: Sending acceptCall command...");
      await _channel.invokeMethod('acceptCall');
    } on PlatformException catch (e) {
      logger.e("❌ Failed to accept call: ${e.message}");
    }
  }

  static Future<void> rejectCall() async {
    try {
      logger.i("📞 Native: Sending rejectCall command...");
      await _channel.invokeMethod('rejectCall');
    } on PlatformException catch (e) {
      logger.e("❌ Failed to reject call: ${e.message}");
    }
  }

  Future<bool> requestPermissions() async {
    // Note: On Android 10+, READ_CALL_LOG might be required for the incoming number.
    // If Permission.phone is not enough, this constant may be missing in this version of the package.
    Map<Permission, PermissionStatus> statuses = await [
      Permission.phone,
      Permission.contacts,
      Permission.notification,
    ].request();
    
    final phoneGranted = statuses[Permission.phone]?.isGranted ?? false;
    final contactsGranted = statuses[Permission.contacts]?.isGranted ?? false;
    
    logger.i("📞 Permissions check - Phone: $phoneGranted, Contacts: $contactsGranted");
    
    return phoneGranted && contactsGranted;
  }
}
