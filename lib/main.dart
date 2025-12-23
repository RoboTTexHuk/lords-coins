import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform, HttpHeaders, HttpClient;
import 'dart:math';

import 'package:appsflyer_sdk/appsflyer_sdk.dart' as af_core;
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show MethodChannel, SystemChrome, SystemUiOverlayStyle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' as r;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'package:logger/logger.dart';
import 'package:lordscoins/pushLORDS.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz_zone;

// ============================================================================
// Константы
// ============================================================================

const String LORDS_CONST_KEY_LOADED_ONCE = "loaded_event_sent_once";
const String LORDS_CONST_STAT_ENDPOINT = "https://dat.slordcoins.space/stat";
const String LORDS_CONST_KEY_CACHED_FCM = "cached_fcm_token";

// ============================================================================
// LORDS_SERVICES_CONTAINER
// ============================================================================

class LORDS_SERVICES_CONTAINER {
  static final LORDS_SERVICES_CONTAINER _lordsInstance =
  LORDS_SERVICES_CONTAINER._lordsInternal();
  LORDS_SERVICES_CONTAINER._lordsInternal();

  factory LORDS_SERVICES_CONTAINER() => _lordsInstance;

  final FlutterSecureStorage lordsFortressSecureStorage =
  const FlutterSecureStorage();
  final LORDS_LOGGER lordsLogger = LORDS_LOGGER();
  final Connectivity lordsConnectivity = Connectivity();
}

class LORDS_LOGGER {
  final Logger _lordsLogger = Logger();

  void lordsInfo(Object lordsMsg) => _lordsLogger.i(lordsMsg);
  void lordsWarn(Object lordsMsg) => _lordsLogger.w(lordsMsg);
  void lordsError(Object lordsMsg) => _lordsLogger.e(lordsMsg);
}

// ============================================================================
// LORDS_NETWORK
// ============================================================================

class LORDS_NETWORK {
  final LORDS_SERVICES_CONTAINER _lordsContainer = LORDS_SERVICES_CONTAINER();

  Future<bool> lordsIsOnline() async {
    final lordsStatus = await _lordsContainer.lordsConnectivity.checkConnectivity();
    return lordsStatus != ConnectivityResult.none;
  }

  Future<void> lordsPostJson(String lordsUrl, Map<String, dynamic> lordsBody) async {
    try {
      await http.post(
        Uri.parse(lordsUrl),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode(lordsBody),
      );
    } catch (lordsE) {
      _lordsContainer.lordsLogger.lordsError("castBottleJson error: $lordsE");
    }
  }
}

// ============================================================================
// LORDS_DEVICE_PROFILE
// ============================================================================

class LORDS_DEVICE_PROFILE {
  String? lordsDeviceId;
  String? lordsSessionId = "mafia-one-off";
  String? lordsPlatform;
  String? lordsOsVersion;
  String? lordsAppVersion;
  String? lordsLanguage;
  String? lordsTimezone;
  bool lordsPushEnabled = true;

  Future<void> lordsCollect() async {
    final lordsDeviceInfoPlugin = DeviceInfoPlugin();
    if (Platform.isAndroid) {
      final lordsInfo = await lordsDeviceInfoPlugin.androidInfo;
      lordsDeviceId = lordsInfo.id;
      lordsPlatform = "android";
      lordsOsVersion = lordsInfo.version.release;
    } else if (Platform.isIOS) {
      final lordsInfo = await lordsDeviceInfoPlugin.iosInfo;
      lordsDeviceId = lordsInfo.identifierForVendor;
      lordsPlatform = "ios";
      lordsOsVersion = lordsInfo.systemVersion;
    }
    final lordsPkg = await PackageInfo.fromPlatform();
    lordsAppVersion = lordsPkg.version;
    lordsLanguage = Platform.localeName.split('_')[0];
    lordsTimezone = tz_zone.local.name;
    lordsSessionId = "voyage-${DateTime.now().millisecondsSinceEpoch}";
  }

  Map<String, dynamic> lordsToMap({String? lordsToken}) => {
    "fcm_token": lordsToken ?? 'missing_token',
    "device_id": lordsDeviceId ?? 'missing_id',
    "app_name": "slordcoins",
    "instance_id": lordsSessionId ?? 'missing_session',
    "platform": lordsPlatform ?? 'missing_system',
    "os_version": lordsOsVersion ?? 'missing_build',
    "app_version": lordsAppVersion ?? 'missing_app',
    "language": lordsLanguage ?? 'en',
    "timezone": lordsTimezone ?? 'UTC',
    "push_enabled": lordsPushEnabled,
  };
}

// ============================================================================
// LORDS_APPSFLYER_CAPTAIN
// ============================================================================

class LORDS_APPSFLYER_CAPTAIN with ChangeNotifier {
  af_core.AppsFlyerOptions? _lordsOptions;
  af_core.AppsflyerSdk? _lordsSdk;

  String lordsAfDeviceId = "";
  String lordsAfPayload = "";

  void lordsInitialize(VoidCallback lordsOnUpdate) {
    final lordsCfg = af_core.AppsFlyerOptions(
      afDevKey: "qsBLmy7dAXDQhowM8V3ca4",
      appId: "6756927521",
      showDebug: true,
      timeToWaitForATTUserAuthorization: 0,
    );
    _lordsOptions = lordsCfg;
    _lordsSdk = af_core.AppsflyerSdk(lordsCfg);

    _lordsSdk?.initSdk(
      registerConversionDataCallback: true,
      registerOnAppOpenAttributionCallback: true,
      registerOnDeepLinkingCallback: true,
    );
    _lordsSdk?.startSDK(
      onSuccess: () =>
          LORDS_SERVICES_CONTAINER().lordsLogger.lordsInfo("Consigliere hoisted"),
      onError: (int lordsC, String lordsM) => LORDS_SERVICES_CONTAINER()
          .lordsLogger
          .lordsError("Consigliere storm $lordsC: $lordsM"),
    );
    _lordsSdk?.onInstallConversionData((lordsData) {
      lordsAfPayload = lordsData.toString();
      lordsOnUpdate();
      notifyListeners();
    });
    _lordsSdk?.getAppsFlyerUID().then((lordsValue) {
      lordsAfDeviceId = lordsValue.toString();
      lordsOnUpdate();
      notifyListeners();
    });
  }
}

// ============================================================================
// Riverpod/Provider
// ============================================================================

final lordsDeviceProfileProvider =
r.FutureProvider<LORDS_DEVICE_PROFILE>((lordsRef) async {
  final lordsProfile = LORDS_DEVICE_PROFILE();
  await lordsProfile.lordsCollect();
  return lordsProfile;
});

final lordsAppsFlyerProvider =
p.ChangeNotifierProvider<LORDS_APPSFLYER_CAPTAIN>(
  create: (_) => LORDS_APPSFLYER_CAPTAIN(),
);

// ============================================================================
// LORDS_BACKGROUND_MESSAGE_HANDLER
// ============================================================================

@pragma('vm:entry-point')
Future<void> lordsBackgroundMessageHandler(RemoteMessage lordsMsg) async {
  LORDS_SERVICES_CONTAINER()
      .lordsLogger
      .lordsInfo("bg-parrot: ${lordsMsg.messageId}");
  LORDS_SERVICES_CONTAINER()
      .lordsLogger
      .lordsInfo("bg-cargo: ${lordsMsg.data}");
}

// ============================================================================
// LORDS_FCM_BRIDGE
// ============================================================================

class LORDS_FCM_BRIDGE extends ChangeNotifier {
  final LORDS_SERVICES_CONTAINER _lordsContainer = LORDS_SERVICES_CONTAINER();
  String? _lordsFcmToken;
  final List<void Function(String)> _lordsWaiters = [];

  String? get lordsToken => _lordsFcmToken;

  LORDS_FCM_BRIDGE() {
    const MethodChannel('com.example.fcm/token')
        .setMethodCallHandler((lordsCall) async {
      if (lordsCall.method == 'setToken') {
        final String lordsT = lordsCall.arguments as String;
        if (lordsT.isNotEmpty) {
          lordsSetToken(lordsT);
        }
      }
    });
    _lordsRestoreToken();
  }

  Future<void> _lordsRestoreToken() async {
    try {
      final lordsSp = await SharedPreferences.getInstance();
      final lordsCached = lordsSp.getString(LORDS_CONST_KEY_CACHED_FCM);
      if (lordsCached != null && lordsCached.isNotEmpty) {
        lordsSetToken(lordsCached, lordsNotifyNative: false);
      } else {
        final lordsSs =
        await _lordsContainer.lordsFortressSecureStorage.read(key: LORDS_CONST_KEY_CACHED_FCM);
        if (lordsSs != null && lordsSs.isNotEmpty) {
          lordsSetToken(lordsSs, lordsNotifyNative: false);
        }
      }
    } catch (_) {}
  }

  void lordsSetToken(String lordsT, {bool lordsNotifyNative = true}) async {
    _lordsFcmToken = lordsT;
    try {
      final lordsSp = await SharedPreferences.getInstance();
      await lordsSp.setString(LORDS_CONST_KEY_CACHED_FCM, lordsT);
      await _lordsContainer.lordsFortressSecureStorage.write(
          key: LORDS_CONST_KEY_CACHED_FCM, value: lordsT);
    } catch (_) {}
    for (final lordsCb in List.of(_lordsWaiters)) {
      try {
        lordsCb(lordsT);
      } catch (lordsE) {
        _lordsContainer.lordsLogger.lordsWarn("parrot-waiter error: $lordsE");
      }
    }
    _lordsWaiters.clear();
    notifyListeners();
  }

  Future<void> lordsAwaitToken(Function(String lordsToken) lordsOnToken) async {
    try {
      await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true);
      if (_lordsFcmToken != null && _lordsFcmToken!.isNotEmpty) {
        lordsOnToken(_lordsFcmToken!);
        return;
      }
      _lordsWaiters.add(lordsOnToken);
    } catch (lordsE) {
      _lordsContainer.lordsLogger.lordsError("ParrotBridge awaitFeather: $lordsE");
    }
  }
}

// ============================================================================
// LORDS_CROWN_LOADER (замена loader — оранжевая очертание короны на черном фоне)
// ============================================================================

class LORDS_CROWN_LOADER extends StatelessWidget {
  const LORDS_CROWN_LOADER({Key? lordsKey}) : super(key: lordsKey);

  @override
  Widget build(BuildContext lordsContext) {
    return Center(
      child: Container(
        width: 150,
        height: 150,
        decoration: BoxDecoration(
          color: Colors.black,
          border: Border.all(color: Colors.orange, width: 4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Icon(
            Icons.workspace_premium, // Crown icon
            color: Colors.orange,
            size: 80,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// LORDS_SPLASH
// ============================================================================

class LORDS_SPLASH extends StatefulWidget {
  const LORDS_SPLASH({Key? lordsKey}) : super(key: lordsKey);

  @override
  State<LORDS_SPLASH> createState() => _LORDS_SPLASH_State();
}

class _LORDS_SPLASH_State extends State<LORDS_SPLASH> {
  final LORDS_FCM_BRIDGE _lordsFcmBridge = LORDS_FCM_BRIDGE();
  bool _lordsOnce = false;
  Timer? _lordsFallbackTimer;
  bool _lordsCoverMuted = false;

  @override
  void initState() {
    super.initState();

    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.black,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ));

    _lordsFcmBridge.lordsAwaitToken((lordsToken) => lordsNavigate(lordsToken));
    _lordsFallbackTimer =
        Timer(const Duration(seconds: 8), () => lordsNavigate(''));

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _lordsCoverMuted = true);
    });
  }

  void lordsNavigate(String lordsToken) {
    if (_lordsOnce) return;
    _lordsOnce = true;
    _lordsFallbackTimer?.cancel();
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
          builder: (lordsContext) => LORDS_MAIN_WEBVIEW(lordsInitialFcmToken: lordsToken)),
    );
  }

  @override
  void dispose() {
    _lordsFallbackTimer?.cancel();
    _lordsFcmBridge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext lordsContext) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: const Stack(
        children: [
          Center(child: LORDS_CROWN_LOADER()),
        ],
      ),
    );
  }
}

// ============================================================================
// LORDS_MAIN_VIEWMODEL + LORDS_MAIN_COURIER
// ============================================================================

class LORDS_MAIN_VIEWMODEL with ChangeNotifier {
  final LORDS_DEVICE_PROFILE lordsDeviceProfile;
  final LORDS_APPSFLYER_CAPTAIN lordsAppsFlyerCaptain;

  LORDS_MAIN_VIEWMODEL({
    required this.lordsDeviceProfile,
    required this.lordsAppsFlyerCaptain,
  });

  Map<String, dynamic> lordsDevicePayload(String? lordsToken) =>
      lordsDeviceProfile.lordsToMap(lordsToken: lordsToken);

  Map<String, dynamic> lordsAppsFlyerPayload(String? lordsToken) => {
    "content": {
      "af_data": lordsAppsFlyerCaptain.lordsAfPayload,
      "af_id": lordsAppsFlyerCaptain.lordsAfDeviceId,
      "fb_app_name": "slordcoins",
      "app_name": "slordcoins",
      "deep": null,
      "bundle_identifier": "com.lora.coins.lordscoins",
      "app_version": "1.0.0",
      "apple_id": "6756927521",
      "fcm_token": lordsToken ?? "no_token",
      "device_id": lordsDeviceProfile.lordsDeviceId ?? "no_device",
      "instance_id": lordsDeviceProfile.lordsSessionId ?? "no_instance",
      "platform": lordsDeviceProfile.lordsPlatform ?? "no_type",
      "os_version": lordsDeviceProfile.lordsOsVersion ?? "no_os",
      "app_version": lordsDeviceProfile.lordsAppVersion ?? "no_app",
      "language": lordsDeviceProfile.lordsLanguage ?? "en",
      "timezone": lordsDeviceProfile.lordsTimezone ?? "UTC",
      "push_enabled": lordsDeviceProfile.lordsPushEnabled,
      "useruid": lordsAppsFlyerCaptain.lordsAfDeviceId,
    },
  };
}

class LORDS_MAIN_COURIER {
  final LORDS_MAIN_VIEWMODEL lordsViewModel;
  final InAppWebViewController Function() lordsGetWebView;

  LORDS_MAIN_COURIER({
    required this.lordsViewModel,
    required this.lordsGetWebView,
  });

  Future<void> lordsSaveDeviceToLocalStorage(String? lordsToken) async {
    final lordsPayload = lordsViewModel.lordsDevicePayload(lordsToken);
    await lordsGetWebView().evaluateJavascript(source: '''
localStorage.setItem('app_data', JSON.stringify(${jsonEncode(lordsPayload)}));
''');
  }

  Future<void> lordsSendRawDataToJs(String? lordsToken) async {
    final lordsPayload = lordsViewModel.lordsAppsFlyerPayload(lordsToken);
    final lordsJsonString = jsonEncode(lordsPayload);
    LORDS_SERVICES_CONTAINER()
        .lordsLogger
        .lordsInfo("SendRawData: $lordsJsonString");
    await lordsGetWebView()
        .evaluateJavascript(source: "sendRawData(${jsonEncode(lordsJsonString)});");
  }
}

// ============================================================================
// Переходы/статистика
// ============================================================================

Future<String> lordsResolveFinalUrl(String lordsStartUrl,
    {int lordsMaxHops = 10}) async {
  final lordsClient = HttpClient();

  try {
    var lordsCurrent = Uri.parse(lordsStartUrl);
    for (int lordsI = 0; lordsI < lordsMaxHops; lordsI++) {
      final lordsReq = await lordsClient.getUrl(lordsCurrent);
      lordsReq.followRedirects = false;
      final lordsRes = await lordsReq.close();
      if (lordsRes.isRedirect) {
        final lordsLoc = lordsRes.headers.value(HttpHeaders.locationHeader);
        if (lordsLoc == null || lordsLoc.isEmpty) break;
        final lordsNext = Uri.parse(lordsLoc);
        lordsCurrent = lordsNext.hasScheme ? lordsNext : lordsCurrent.resolveUri(lordsNext);
        continue;
      }
      return lordsCurrent.toString();
    }
    return lordsCurrent.toString();
  } catch (lordsE) {
    debugPrint("chartFinalUrl error: $lordsE");
    return lordsStartUrl;
  } finally {
    lordsClient.close(force: true);
  }
}

Future<void> lordsPostStat({
  required String lordsEvent,
  required int lordsTimeStart,
  required String lordsUrl,
  required int lordsTimeFinish,
  required String lordsAppSid,
  int? lordsFirstPageLoadTs,
}) async {
  try {
    final lordsFinalUrl = await lordsResolveFinalUrl(lordsUrl);
    final lordsPayload = {
      "event": lordsEvent,
      "timestart": lordsTimeStart,
      "timefinsh": lordsTimeFinish,
      "url": lordsFinalUrl,
      "appleID": "6756927521",
      "open_count": "$lordsAppSid/$lordsTimeStart",
    };

    print("loadingstatinsic $lordsPayload");
    final lordsRes = await http.post(
      Uri.parse("$LORDS_CONST_STAT_ENDPOINT/$lordsAppSid"),
      headers: {"Content-Type": "application/json"},
      body: jsonEncode(lordsPayload),
    );
    print(" ur _loaded$LORDS_CONST_STAT_ENDPOINT/$lordsAppSid");
    debugPrint("_postStat status=${lordsRes.statusCode} body=${lordsRes.body}");
  } catch (lordsE) {
    debugPrint("_postStat error: $lordsE");
  }
}

// ============================================================================
// LORDS_MAIN_WEBVIEW (бывший CaptainHarbor)
// ============================================================================

class LORDS_MAIN_WEBVIEW extends StatefulWidget {
  final String? lordsInitialFcmToken;
  const LORDS_MAIN_WEBVIEW({Key? lordsKey, required this.lordsInitialFcmToken})
      : super(key: lordsKey);

  @override
  State<LORDS_MAIN_WEBVIEW> createState() => _LORDS_MAIN_WEBVIEW_State();
}

class _LORDS_MAIN_WEBVIEW_State extends State<LORDS_MAIN_WEBVIEW>
    with WidgetsBindingObserver {
  late InAppWebViewController lordsWebViewController;
  bool lordsShowSpinner = false;
  final String lordsHomeUrl = "https://dat.slordcoins.space/";
  final LORDS_DEVICE_PROFILE lordsDeviceProfile = LORDS_DEVICE_PROFILE();
  final LORDS_APPSFLYER_CAPTAIN lordsAppsFlyerCaptain =
  LORDS_APPSFLYER_CAPTAIN();

  int lordsReloadKey = 0;
  DateTime? lordsBackgroundTime;
  bool lordsVeilHidden = false;
  double lordsProgress = 0.0;
  late Timer lordsProgressTimer;
  final int lordsWarmSeconds = 6;
  bool lordsSplashCover = true;

  bool lordsLoadedEventSentOnce = false;
  int? lordsFirstPageTimestamp;

  LORDS_MAIN_COURIER? lordsMainCourier;
  LORDS_MAIN_VIEWMODEL? lordsMainViewModel;

  String lordsCurrentUrl = "";
  var lordsStartLoadTs = 0;

  final Set<String> lordsSchemes = {
    'tg',
    'telegram',
    'whatsapp',
    'viber',
    'skype',
    'fb-messenger',
    'sgnl',
    'tel',
    'mailto',
    'bnl',
    'fb',
    'instagram',
    'twitter',
    'x',
  };

  final Set<String> lordsExternalHosts = {
    't.me',
    'telegram.me',
    'telegram.dog',
    'wa.me',
    'api.whatsapp.com',
    'chat.whatsapp.com',
    'm.me',
    'signal.me',
    'bnl.com',
    'www.bnl.com',
    'x.com',
    'www.x.com',
    'twitter.com',
    'www.twitter.com',
    'facebook.com',
    'www.facebook.com',
    'm.facebook.com',
    'instagram.com',
    'www.instagram.com',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    lordsFirstPageTimestamp = DateTime.now().millisecondsSinceEpoch;

    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => lordsSplashCover = false);
    });

    Future.delayed(const Duration(seconds: 7), () {
      if (!mounted) return;
      setState(() => lordsVeilHidden = true);
    });

    lordsBoot();
  }

  Future<void> lordsLoadFlagLoadedOnce() async {
    final lordsSp = await SharedPreferences.getInstance();
    lordsLoadedEventSentOnce =
        lordsSp.getBool(LORDS_CONST_KEY_LOADED_ONCE) ?? false;
  }

  Future<void> lordsSaveFlagLoadedOnce() async {
    final lordsSp = await SharedPreferences.getInstance();
    await lordsSp.setBool(LORDS_CONST_KEY_LOADED_ONCE, true);
    lordsLoadedEventSentOnce = true;
  }

  Future<void> lordsSendLoadedOnce({
    required String lordsUrl,
    required int lordsTimestart,
  }) async {
    if (lordsLoadedEventSentOnce) {
      print("Loaded already sent, skipping");
      return;
    }
    final lordsNow = DateTime.now().millisecondsSinceEpoch;
    await lordsPostStat(
      lordsEvent: "Loaded",
      lordsTimeStart: lordsTimestart,
      lordsTimeFinish: lordsNow,
      lordsUrl: lordsUrl,
      lordsAppSid: lordsAppsFlyerCaptain.lordsAfDeviceId,
      lordsFirstPageLoadTs: lordsFirstPageTimestamp,
    );
    await lordsSaveFlagLoadedOnce();
  }

  void lordsBoot() {
    lordsStartProgress();
    lordsBindPushListeners();
    lordsAppsFlyerCaptain.lordsInitialize(() => setState(() {}));
    lordsBindNativeNotificationChannel();
    lordsPrepareDeviceProfile();

    Future.delayed(const Duration(seconds: 6), () async {
      await lordsPushDeviceData();
      await lordsPushAppsFlyerData();
    });
  }

  void lordsBindPushListeners() {
    FirebaseMessaging.onMessage.listen((lordsMsg) {
      final lordsLink = lordsMsg.data['uri'];
      if (lordsLink != null) {
        lordsNavigateTo(lordsLink.toString());
      } else {
        lordsResetToHome();
      }
    });
    FirebaseMessaging.onMessageOpenedApp.listen((lordsMsg) {
      final lordsLink = lordsMsg.data['uri'];
      if (lordsLink != null) {
        lordsNavigateTo(lordsLink.toString());
      } else {
        lordsResetToHome();
      }
    });
  }

  void lordsBindNativeNotificationChannel() {
    MethodChannel('com.example.fcm/notification')
        .setMethodCallHandler((lordsCall) async {
      if (lordsCall.method == "onNotificationTap") {
        final Map<String, dynamic> lordsPayload =
        Map<String, dynamic>.from(lordsCall.arguments);
        if (lordsPayload["uri"] != null &&
            !lordsPayload["uri"].contains("Нет URI")) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(
                builder: (lordsContext) =>
                    LORDS_CASINO_TABLE (lordsPayload["uri"].toString())),
                (route) => false,
          );
        }
      }
    });
  }

  Future<void> lordsPrepareDeviceProfile() async {
    try {
      await lordsDeviceProfile.lordsCollect();
      await lordsRequestPushPermissions();
      lordsMainViewModel = LORDS_MAIN_VIEWMODEL(
        lordsDeviceProfile: lordsDeviceProfile,
        lordsAppsFlyerCaptain: lordsAppsFlyerCaptain,
      );
      lordsMainCourier = LORDS_MAIN_COURIER(
        lordsViewModel: lordsMainViewModel!,
        lordsGetWebView: () => lordsWebViewController,
      );
      await lordsLoadFlagLoadedOnce();
    } catch (lordsE) {
      LORDS_SERVICES_CONTAINER()
          .lordsLogger
          .lordsError("prepare-quartermaster fail: $lordsE");
    }
  }

  Future<void> lordsRequestPushPermissions() async {
    FirebaseMessaging lordsMessaging = FirebaseMessaging.instance;
    await lordsMessaging.requestPermission(
        alert: true, badge: true, sound: true);
  }

  void lordsNavigateTo(String lordsUrl) async {
    if (lordsWebViewController != null) {
      await lordsWebViewController
          .loadUrl(urlRequest: URLRequest(url: WebUri(lordsUrl)));
    }
  }

  void lordsResetToHome() async {
    Future.delayed(const Duration(seconds: 3), () {
      if (lordsWebViewController != null) {
        lordsWebViewController
            .loadUrl(urlRequest: URLRequest(url: WebUri(lordsHomeUrl)));
      }
    });
  }

  Future<void> lordsPushDeviceData() async {
    LORDS_SERVICES_CONTAINER()
        .lordsLogger
        .lordsInfo("TOKEN ship ${widget.lordsInitialFcmToken}");
    if (!mounted) return;
    setState(() => lordsShowSpinner = true);
    try {
      await lordsMainCourier
          ?.lordsSaveDeviceToLocalStorage(widget.lordsInitialFcmToken);
    } finally {
      if (mounted) setState(() => lordsShowSpinner = false);
    }
  }

  Future<void> lordsPushAppsFlyerData() async {
    await lordsMainCourier
        ?.lordsSendRawDataToJs(widget.lordsInitialFcmToken);
  }

  void lordsStartProgress() {
    int lordsN = 0;
    lordsProgress = 0.0;
    lordsProgressTimer =
        Timer.periodic(const Duration(milliseconds: 100), (lordsTimer) {
          if (!mounted) return;
          setState(() {
            lordsN++;
            lordsProgress = lordsN / (lordsWarmSeconds * 10);
            if (lordsProgress >= 1.0) {
              lordsProgress = 1.0;
              lordsProgressTimer.cancel();
            }
          });
        });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lordsState) {
    if (lordsState == AppLifecycleState.paused) {
      lordsBackgroundTime = DateTime.now();
    }
    if (lordsState == AppLifecycleState.resumed) {
      if (Platform.isIOS && lordsBackgroundTime != null) {
        final lordsNow = DateTime.now();
        final lordsDiff = lordsNow.difference(lordsBackgroundTime!);
        if (lordsDiff > const Duration(minutes: 25)) {
          lordsHardReload();
        }
      }
      lordsBackgroundTime = null;
    }
  }

  void lordsHardReload() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
            builder: (lordsContext) =>
                LORDS_MAIN_WEBVIEW(lordsInitialFcmToken: widget.lordsInitialFcmToken)),
            (route) => false,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    lordsProgressTimer.cancel();
    super.dispose();
  }

  // ================== URL helpers ==================

  bool lordsIsBareEmail(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme;
    if (lordsScheme.isNotEmpty) return false;
    final lordsRaw = lordsUri.toString();
    return lordsRaw.contains('@') && !lordsRaw.contains(' ');
  }

  Uri lordsToMailto(Uri lordsUri) {
    final lordsFull = lordsUri.toString();
    final lordsParts = lordsFull.split('?');
    final lordsEmail = lordsParts.first;
    final lordsQp =
    lordsParts.length > 1 ? Uri.splitQueryString(lordsParts[1]) : <String, String>{};
    return Uri(
      scheme: 'mailto',
      path: lordsEmail,
      queryParameters: lordsQp.isEmpty ? null : lordsQp,
    );
  }

  bool lordsIsPlatformLink(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme.toLowerCase();
    if (lordsSchemes.contains(lordsScheme)) return true;

    if (lordsScheme == 'http' || lordsScheme == 'https') {
      final lordsHost = lordsUri.host.toLowerCase();
      if (lordsExternalHosts.contains(lordsHost)) return true;
      if (lordsHost.endsWith('t.me')) return true;
      if (lordsHost.endsWith('wa.me')) return true;
      if (lordsHost.endsWith('m.me')) return true;
      if (lordsHost.endsWith('signal.me')) return true;
      if (lordsHost.endsWith('x.com')) return true;
      if (lordsHost.endsWith('twitter.com')) return true;
      if (lordsHost.endsWith('facebook.com')) return true;
      if (lordsHost.endsWith('instagram.com')) return true;
    }
    return false;
  }

  Uri lordsNormalizeToHttp(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme.toLowerCase();

    if (lordsScheme == 'tg' || lordsScheme == 'telegram') {
      final lordsQp = lordsUri.queryParameters;
      final lordsDomain = lordsQp['domain'];
      if (lordsDomain != null && lordsDomain.isNotEmpty) {
        return Uri.https('t.me', '/$lordsDomain',
            {if (lordsQp['start'] != null) 'start': lordsQp['start']!});
      }
      final lordsPath = lordsUri.path.isNotEmpty ? lordsUri.path : '';
      return Uri.https(
        't.me',
        '/$lordsPath',
        lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters,
      );
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https') &&
        lordsUri.host.toLowerCase().endsWith('t.me')) {
      return lordsUri;
    }

    if (lordsScheme == 'viber') return lordsUri;

    if (lordsScheme == 'whatsapp') {
      final lordsQp = lordsUri.queryParameters;
      final lordsPhone = lordsQp['phone'];
      final lordsText = lordsQp['text'];
      if (lordsPhone != null && lordsPhone.isNotEmpty) {
        return Uri.https(
          'wa.me',
          '/${lordsDigitsOnly(lordsPhone)}',
          {if (lordsText != null && lordsText.isNotEmpty) 'text': lordsText},
        );
      }
      return Uri.https(
        'wa.me',
        '/',
        {if (lordsText != null && lordsText.isNotEmpty) 'text': lordsText},
      );
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https') &&
        (lordsUri.host.toLowerCase().endsWith('wa.me') ||
            lordsUri.host.toLowerCase().endsWith('whatsapp.com'))) {
      return lordsUri;
    }

    if (lordsScheme == 'skype') return lordsUri;

    if (lordsScheme == 'fb-messenger') {
      final lordsPath =
      lordsUri.pathSegments.isNotEmpty ? lordsUri.pathSegments.join('/') : '';
      final lordsQp = lordsUri.queryParameters;
      final lordsId = lordsQp['id'] ?? lordsQp['user'] ?? lordsPath;
      if (lordsId.isNotEmpty) {
        return Uri.https(
          'm.me',
          '/$lordsId',
          lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters,
        );
      }
      return Uri.https(
        'm.me',
        '/',
        lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters,
      );
    }

    if (lordsScheme == 'sgnl') {
      final lordsQp = lordsUri.queryParameters;
      final lordsPh = lordsQp['phone'];
      final lordsUn = lordsUri.queryParameters['username'];
      if (lordsPh != null && lordsPh.isNotEmpty) {
        return Uri.https('signal.me', '/#p/${lordsDigitsOnly(lordsPh)}');
      }
      if (lordsUn != null && lordsUn.isNotEmpty) {
        return Uri.https('signal.me', '/#u/$lordsUn');
      }
      final lordsPath = lordsUri.pathSegments.join('/');
      if (lordsPath.isNotEmpty) {
        return Uri.https('signal.me', '/$lordsPath',
            lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
      }
      return lordsUri;
    }

    if (lordsScheme == 'tel') {
      return Uri.parse('tel:${lordsDigitsOnly(lordsUri.path)}');
    }

    if (lordsScheme == 'mailto') return lordsUri;

    if (lordsScheme == 'bnl') {
      final lordsNewPath = lordsUri.path.isNotEmpty ? lordsUri.path : '';
      return Uri.https(
        'bnl.com',
        '/$lordsNewPath',
        lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters,
      );
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https')) {
      final lordsHost = lordsUri.host.toLowerCase();
      if (lordsHost.endsWith('x.com') ||
          lordsHost.endsWith('twitter.com') ||
          lordsHost.endsWith('facebook.com') ||
          lordsHost.startsWith('m.facebook.com') ||
          lordsHost.endsWith('instagram.com')) {
        return lordsUri;
      }
    }

    if (lordsScheme == 'fb' ||
        lordsScheme == 'instagram' ||
        lordsScheme == 'twitter' ||
        lordsScheme == 'x') {
      return lordsUri;
    }

    return lordsUri;
  }

  Future<bool> lordsOpenMailInWeb(Uri lordsMailto) async {
    final lordsWebUri = lordsToGmailWebUri(lordsMailto);
    return await lordsOpenInBrowser(lordsWebUri);
  }

  Uri lordsToGmailWebUri(Uri lordsMail) {
    final lordsQp = lordsMail.queryParameters;
    final lordsParams = <String, String>{
      'view': 'cm',
      'fs': '1',
      if (lordsMail.path.isNotEmpty) 'to': lordsMail.path,
      if ((lordsQp['subject'] ?? '').isNotEmpty) 'su': lordsQp['subject']!,
      if ((lordsQp['body'] ?? '').isNotEmpty) 'body': lordsQp['body']!,
      if ((lordsQp['cc'] ?? '').isNotEmpty) 'cc': lordsQp['cc']!,
      if ((lordsQp['bcc'] ?? '').isNotEmpty) 'bcc': lordsQp['bcc']!,
    };
    return Uri.https('mail.google.com', '/mail/', lordsParams);
  }

  Future<bool> lordsOpenInBrowser(Uri lordsUri) async {
    try {
      if (await launchUrl(lordsUri, mode: LaunchMode.inAppBrowserView)) {
        return true;
      }
      return await launchUrl(lordsUri, mode: LaunchMode.externalApplication);
    } catch (lordsE) {
      debugPrint('openInAppBrowser error: $lordsE; url=$lordsUri');
      try {
        return await launchUrl(lordsUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }

  String lordsDigitsOnly(String lordsS) =>
      lordsS.replaceAll(RegExp(r'[^0-9+]'), '');

  @override
  Widget build(BuildContext lordsContext) {
    lordsBindNativeNotificationChannel(); // повторная привязка

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            if (lordsSplashCover)
              const LORDS_CROWN_LOADER()
            else
              Container(
                color: Colors.black,
                child: Stack(
                  children: [
                    InAppWebView(
                      key: ValueKey(lordsReloadKey),
                      initialSettings: InAppWebViewSettings(
                        javaScriptEnabled: true,
                        disableDefaultErrorPage: true,
                        mediaPlaybackRequiresUserGesture: false,
                        allowsInlineMediaPlayback: true,
                        allowsPictureInPictureMediaPlayback: true,
                        useOnDownloadStart: true,
                        javaScriptCanOpenWindowsAutomatically: true,
                        useShouldOverrideUrlLoading: true,
                        supportMultipleWindows: true,
                        transparentBackground: true,
                      ),
                      initialUrlRequest:
                      URLRequest(url: WebUri(lordsHomeUrl)),
                      onWebViewCreated: (lordsController) {
                        lordsWebViewController = lordsController;

                        lordsMainViewModel ??= LORDS_MAIN_VIEWMODEL(
                          lordsDeviceProfile: lordsDeviceProfile,
                          lordsAppsFlyerCaptain: lordsAppsFlyerCaptain,
                        );
                        lordsMainCourier ??= LORDS_MAIN_COURIER(
                          lordsViewModel: lordsMainViewModel!,
                          lordsGetWebView: () => lordsWebViewController,
                        );

                        lordsWebViewController.addJavaScriptHandler(
                          handlerName: 'onServerResponse',
                          callback: (lordsArgs) {
                            try {
                              final lordsSaved = lordsArgs.isNotEmpty &&
                                  lordsArgs[0] is Map &&
                                  lordsArgs[0]['savedata'].toString() == "false";

                              print("Load True " + lordsArgs[0].toString());
                              if (lordsSaved) {

                              }
                            } catch (_) {}
                            if (lordsArgs.isEmpty) return null;
                            try {
                              return lordsArgs
                                  .reduce((lordsCurr, lordsNext) => lordsCurr + lordsNext);
                            } catch (_) {
                              return lordsArgs.first;
                            }
                          },
                        );
                      },
                      onLoadStart: (lordsController, lordsUrl) async {
                        setState(() {
                          lordsStartLoadTs =
                              DateTime.now().millisecondsSinceEpoch;
                        });
                        setState(() => lordsShowSpinner = true);
                        final lordsCurrent = lordsUrl;
                        if (lordsCurrent != null) {
                          if (lordsIsBareEmail(lordsCurrent)) {
                            try {
                              await lordsController.stopLoading();
                            } catch (_) {}
                            final lordsMailto = lordsToMailto(lordsCurrent);
                            await lordsOpenMailInWeb(lordsMailto);
                            return;
                          }
                          final lordsScheme =
                          lordsCurrent.scheme.toLowerCase();
                          if (lordsScheme != 'http' && lordsScheme != 'https') {
                            try {
                              await lordsController.stopLoading();
                            } catch (_) {}
                          }
                        }
                      },
                      onLoadError:
                          (lordsController, lordsUrl, lordsCode, lordsMessage) async {
                        final lordsNow = DateTime.now().millisecondsSinceEpoch;
                        final lordsEv =
                            "InAppWebViewError(code=$lordsCode, message=$lordsMessage)";
                        await lordsPostStat(
                          lordsEvent: lordsEv,
                          lordsTimeStart: lordsNow,
                          lordsTimeFinish: lordsNow,
                          lordsUrl: lordsUrl?.toString() ?? '',
                          lordsAppSid: lordsAppsFlyerCaptain.lordsAfDeviceId,
                          lordsFirstPageLoadTs: lordsFirstPageTimestamp,
                        );
                        if (mounted) {
                          setState(() => lordsShowSpinner = false);
                        }
                      },
                      onReceivedHttpError: (lordsController, lordsRequest,
                          lordsErrorResponse) async {
                        final lordsNow = DateTime.now().millisecondsSinceEpoch;
                        final lordsEv =
                            "HTTPError(status=${lordsErrorResponse.statusCode}, reason=${lordsErrorResponse.reasonPhrase})";
                        await lordsPostStat(
                          lordsEvent: lordsEv,
                          lordsTimeStart: lordsNow,
                          lordsTimeFinish: lordsNow,
                          lordsUrl: lordsRequest.url?.toString() ?? '',
                          lordsAppSid: lordsAppsFlyerCaptain.lordsAfDeviceId,
                          lordsFirstPageLoadTs: lordsFirstPageTimestamp,
                        );
                      },
                      onReceivedError:
                          (lordsController, lordsRequest, lordsError) async {
                        final lordsNow = DateTime.now().millisecondsSinceEpoch;
                        final lordsDesc =
                        (lordsError.description ?? '').toString();
                        final lordsEv =
                            "WebResourceError(code=${lordsError}, message=$lordsDesc)";
                        await lordsPostStat(
                          lordsEvent: lordsEv,
                          lordsTimeStart: lordsNow,
                          lordsTimeFinish: lordsNow,
                          lordsUrl: lordsRequest.url?.toString() ?? '',
                          lordsAppSid: lordsAppsFlyerCaptain.lordsAfDeviceId,
                          lordsFirstPageLoadTs: lordsFirstPageTimestamp,
                        );
                      },
                      onLoadStop: (lordsController, lordsUrl) async {
                        await lordsController.evaluateJavascript(
                            source: "console.log('Harbor up!');");
                        await lordsPushDeviceData();
                        await lordsPushAppsFlyerData();

                        setState(() =>
                        lordsCurrentUrl = lordsUrl.toString());

                        Future.delayed(const Duration(seconds: 20), () {
                          lordsSendLoadedOnce(
                            lordsUrl: lordsCurrentUrl.toString(),
                            lordsTimestart: lordsStartLoadTs,
                          );
                        });

                        if (mounted) {
                          setState(() => lordsShowSpinner = false);
                        }
                      },
                      shouldOverrideUrlLoading:
                          (lordsController, lordsAction) async {
                        final lordsUri = lordsAction.request.url;
                        if (lordsUri == null) {
                          return NavigationActionPolicy.ALLOW;
                        }

                        if (lordsIsBareEmail(lordsUri)) {
                          final lordsMailto = lordsToMailto(lordsUri);
                          await lordsOpenMailInWeb(lordsMailto);
                          return NavigationActionPolicy.CANCEL;
                        }

                        final lordsScheme = lordsUri.scheme.toLowerCase();

                        if (lordsScheme == 'mailto') {
                          await lordsOpenMailInWeb(lordsUri);
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (lordsScheme == 'tel') {
                          await launchUrl(lordsUri,
                              mode: LaunchMode.externalApplication);
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (lordsIsPlatformLink(lordsUri)) {
                          final lordsWeb = lordsNormalizeToHttp(lordsUri);

                          final lordsHost =
                          (lordsWeb.host.isNotEmpty ? lordsWeb.host : lordsUri.host)
                              .toLowerCase();
                          final lordsIsSocial = lordsHost.endsWith('x.com') ||
                              lordsHost.endsWith('twitter.com') ||
                              lordsHost.endsWith('facebook.com') ||
                              lordsHost.startsWith('m.facebook.com') ||
                              lordsHost.endsWith('instagram.com') ||
                              lordsHost.endsWith('t.me') ||
                              lordsHost.endsWith('telegram.me') ||
                              lordsHost.endsWith('telegram.dog');

                          if (lordsIsSocial) {
                            await lordsOpenInBrowser(
                                lordsWeb.scheme == 'http' ||
                                    lordsWeb.scheme == 'https'
                                    ? lordsWeb
                                    : lordsUri);
                            return NavigationActionPolicy.CANCEL;
                          }

                          if (lordsWeb.scheme == 'http' || lordsWeb == lordsUri) {
                            await lordsOpenInBrowser(lordsWeb);
                          } else {
                            try {
                              if (await canLaunchUrl(lordsUri)) {
                                await launchUrl(lordsUri,
                                    mode: LaunchMode.externalApplication);
                              } else if (lordsWeb != lordsUri &&
                                  (lordsWeb.scheme == 'http' ||
                                      lordsWeb.scheme == 'https')) {
                                await lordsOpenInBrowser(lordsWeb);
                              }
                            } catch (_) {}
                          }
                          return NavigationActionPolicy.CANCEL;
                        }

                        if (lordsScheme != 'http' && lordsScheme != 'https') {
                          return NavigationActionPolicy.CANCEL;
                        }

                        return NavigationActionPolicy.ALLOW;
                      },
                      onCreateWindow: (lordsController, lordsRequest) async {
                        final lordsUri = lordsRequest.request.url;
                        if (lordsUri == null) return false;

                        if (lordsIsBareEmail(lordsUri)) {
                          final lordsMailto = lordsToMailto(lordsUri);
                          await lordsOpenMailInWeb(lordsMailto);
                          return false;
                        }

                        final lordsScheme = lordsUri.scheme.toLowerCase();

                        if (lordsScheme == 'mailto') {
                          await lordsOpenMailInWeb(lordsUri);
                          return false;
                        }

                        if (lordsScheme == 'tel') {
                          await launchUrl(lordsUri,
                              mode: LaunchMode.externalApplication);
                          return false;
                        }

                        if (lordsIsPlatformLink(lordsUri)) {
                          final lordsWeb = lordsNormalizeToHttp(lordsUri);

                          final lordsHost =
                          (lordsWeb.host.isNotEmpty ? lordsWeb.host : lordsUri.host)
                              .toLowerCase();
                          final lordsIsSocial = lordsHost.endsWith('x.com') ||
                              lordsHost.endsWith('twitter.com') ||
                              lordsHost.endsWith('facebook.com') ||
                              lordsHost.startsWith('m.facebook.com') ||
                              lordsHost.endsWith('instagram.com') ||
                              lordsHost.endsWith('t.me') ||
                              lordsHost.endsWith('telegram.me') ||
                              lordsHost.endsWith('telegram.dog');

                          if (lordsIsSocial) {
                            await lordsOpenInBrowser(
                                lordsWeb.scheme == 'http' ||
                                    lordsWeb.scheme == 'https'
                                    ? lordsWeb
                                    : lordsUri);
                            return false;
                          }

                          if (lordsWeb.scheme == 'http' ||
                              lordsWeb.scheme == 'https') {
                            await lordsOpenInBrowser(lordsWeb);
                          } else {
                            try {
                              if (await canLaunchUrl(lordsUri)) {
                                await launchUrl(lordsUri,
                                    mode: LaunchMode.externalApplication);
                              } else if (lordsWeb != lordsUri &&
                                  (lordsWeb.scheme == 'http' ||
                                      lordsWeb.scheme == 'https')) {
                                await lordsOpenInBrowser(lordsWeb);
                              }
                            } catch (_) {}
                          }
                          return false;
                        }

                        if (lordsScheme == 'http' || lordsScheme == 'https') {
                          lordsController.loadUrl(
                              urlRequest: URLRequest(url: lordsUri));
                        }
                        return false;
                      },
                      onDownloadStartRequest:
                          (lordsController, lordsRequest) async {
                        await lordsOpenInBrowser(lordsRequest.url);
                      },
                    ),
                    Visibility(
                      visible: !lordsVeilHidden,
                      child: const LORDS_CROWN_LOADER(),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// LORDS_EXTERNAL_WEBVIEW (бывший CaptainDeck)
// ============================================================================

class LORDS_EXTERNAL_WEBVIEW extends StatefulWidget
    with WidgetsBindingObserver {
  final String lordsExternalUrl;
  const LORDS_EXTERNAL_WEBVIEW(this.lordsExternalUrl, {Key? lordsKey})
      : super(key: lordsKey);

  @override
  State<LORDS_EXTERNAL_WEBVIEW> createState() =>
      _LORDS_EXTERNAL_WEBVIEW_State();
}

class _LORDS_EXTERNAL_WEBVIEW_State extends State<LORDS_EXTERNAL_WEBVIEW>
    with WidgetsBindingObserver {
  late InAppWebViewController lordsExternalController;

  final Set<String> lordsSchemes = {
    'tg',
    'telegram',
    'whatsapp',
    'viber',
    'skype',
    'fb-messenger',
    'sgnl',
    'tel',
    'mailto',
    'bnl',
    'fb',
    'instagram',
    'twitter',
    'x',
  };

  final Set<String> lordsExternalHosts = {
    't.me',
    'telegram.me',
    'telegram.dog',
    'wa.me',
    'api.whatsapp.com',
    'chat.whatsapp.com',
    'm.me',
    'signal.me',
    'bnl.com',
    'www.bnl.com',
    'x.com',
    'www.x.com',
    'twitter.com',
    'www.twitter.com',
    'facebook.com',
    'www.facebook.com',
    'm.facebook.com',
    'instagram.com',
    'www.instagram.com',
  };

  bool lordsIsBareEmail(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme;
    if (lordsScheme.isNotEmpty) return false;
    final lordsRaw = lordsUri.toString();
    return lordsRaw.contains('@') && !lordsRaw.contains(' ');
  }

  Uri lordsToMailto(Uri lordsUri) {
    final lordsFull = lordsUri.toString();
    final lordsParts = lordsFull.split('?');
    final lordsEmail = lordsParts.first;
    final lordsQp =
    lordsParts.length > 1 ? Uri.splitQueryString(lordsParts[1]) : <String, String>{};
    return Uri(
      scheme: 'mailto',
      path: lordsEmail,
      queryParameters: lordsQp.isEmpty ? null : lordsQp,
    );
  }

  bool lordsIsPlatformLink(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme.toLowerCase();
    if (lordsSchemes.contains(lordsScheme)) return true;

    if (lordsScheme == 'http' || lordsScheme == 'https') {
      final lordsHost = lordsUri.host.toLowerCase();
      if (lordsExternalHosts.contains(lordsHost)) return true;
      if (lordsHost.endsWith('t.me')) return true;
      if (lordsHost.endsWith('wa.me')) return true;
      if (lordsHost.endsWith('m.me')) return true;
      if (lordsHost.endsWith('signal.me')) return true;
      if (lordsHost.endsWith('x.com')) return true;
      if (lordsHost.endsWith('twitter.com')) return true;
      if (lordsHost.endsWith('facebook.com')) return true;
      if (lordsHost.endsWith('instagram.com')) return true;
    }
    return false;
  }

  Uri lordsNormalizeToHttp(Uri lordsUri) {
    final lordsScheme = lordsUri.scheme.toLowerCase();

    if (lordsScheme == 'tg' || lordsScheme == 'telegram') {
      final lordsQp = lordsUri.queryParameters;
      final lordsDomain = lordsQp['domain'];
      if (lordsDomain != null && lordsDomain.isNotEmpty) {
        return Uri.https('t.me', '/$lordsDomain',
            {if (lordsQp['start'] != null) 'start': lordsQp['start']!});
      }
      final lordsPath = lordsUri.path.isNotEmpty ? lordsUri.path : '';
      return Uri.https(
          't.me',
          '/$lordsPath',
          lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https') &&
        lordsUri.host.toLowerCase().endsWith('t.me')) {
      return lordsUri;
    }

    if (lordsScheme == 'viber') return lordsUri;

    if (lordsScheme == 'whatsapp') {
      final lordsQp = lordsUri.queryParameters;
      final lordsPhone = lordsQp['phone'];
      final lordsText = lordsQp['text'];
      if (lordsPhone != null && lordsPhone.isNotEmpty) {
        return Uri.https('wa.me', '/${lordsDigitsOnly(lordsPhone)}',
            {if (lordsText != null && lordsText.isNotEmpty) 'text': lordsText});
      }
      return Uri.https('wa.me', '/',
          {if (lordsText != null && lordsText.isNotEmpty) 'text': lordsText});
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https') &&
        (lordsUri.host.toLowerCase().endsWith('wa.me') ||
            lordsUri.host.toLowerCase().endsWith('whatsapp.com'))) {
      return lordsUri;
    }

    if (lordsScheme == 'skype') return lordsUri;

    if (lordsScheme == 'fb-messenger') {
      final lordsPath =
      lordsUri.pathSegments.isNotEmpty ? lordsUri.pathSegments.join('/') : '';
      final lordsQp = lordsUri.queryParameters;
      final lordsId = lordsQp['id'] ?? lordsQp['user'] ?? lordsPath;
      if (lordsId.isNotEmpty) {
        return Uri.https('m.me', '/$lordsId',
            lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
      }
      return Uri.https('m.me', '/',
          lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
    }

    if (lordsScheme == 'sgnl') {
      final lordsQp = lordsUri.queryParameters;
      final lordsPh = lordsQp['phone'];
      final lordsUn = lordsUri.queryParameters['username'];
      if (lordsPh != null && lordsPh.isNotEmpty) {
        return Uri.https('signal.me', '/#p/${lordsDigitsOnly(lordsPh)}');
      }
      if (lordsUn != null && lordsUn.isNotEmpty) {
        return Uri.https('signal.me', '/#u/$lordsUn');
      }
      final lordsPath = lordsUri.pathSegments.join('/');
      if (lordsPath.isNotEmpty) {
        return Uri.https('signal.me', '/$lordsPath',
            lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
      }
      return lordsUri;
    }

    if (lordsScheme == 'tel') {
      return Uri.parse('tel:${lordsDigitsOnly(lordsUri.path)}');
    }

    if (lordsScheme == 'mailto') return lordsUri;

    if (lordsScheme == 'bnl') {
      final lordsNewPath = lordsUri.path.isNotEmpty ? lordsUri.path : '';
      return Uri.https('bnl.com', '/$lordsNewPath',
          lordsUri.queryParameters.isEmpty ? null : lordsUri.queryParameters);
    }

    if ((lordsScheme == 'http' || lordsScheme == 'https')) {
      final lordsHost = lordsUri.host.toLowerCase();
      if (lordsHost.endsWith('x.com') ||
          lordsHost.endsWith('twitter.com') ||
          lordsHost.endsWith('facebook.com') ||
          lordsHost.startsWith('m.facebook.com') ||
          lordsHost.endsWith('instagram.com')) {
        return lordsUri;
      }
    }

    if (lordsScheme == 'fb' || lordsScheme == 'instagram' || lordsScheme == 'twitter' || lordsScheme == 'x') {
      return lordsUri;
    }

    return lordsUri;
  }

  Future<bool> lordsOpenMailInWeb(Uri lordsMailto) async {
    final lordsWeb = lordsToGmailWebUri(lordsMailto);
    return await lordsOpenInBrowser(lordsWeb);
  }

  Uri lordsToGmailWebUri(Uri lordsMail) {
    final lordsQp = lordsMail.queryParameters;
    final lordsParams = <String, String>{
      'view': 'cm',
      'fs': '1',
      if (lordsMail.path.isNotEmpty) 'to': lordsMail.path,
      if ((lordsQp['subject'] ?? '').isNotEmpty) 'su': lordsQp['subject']!,
      if ((lordsQp['body'] ?? '').isNotEmpty) 'body': lordsQp['body']!,
      if ((lordsQp['cc'] ?? '').isNotEmpty) 'cc': lordsQp['cc']!,
      if ((lordsQp['bcc'] ?? '').isNotEmpty) 'bcc': lordsQp['bcc']!,
    };
    return Uri.https('mail.google.com', '/mail/', lordsParams);
  }

  Future<bool> lordsOpenInBrowser(Uri lordsUri) async {
    try {
      if (await launchUrl(lordsUri, mode: LaunchMode.inAppBrowserView)) {
        return true;
      }
      return await launchUrl(lordsUri, mode: LaunchMode.externalApplication);
    } catch (lordsE) {
      debugPrint('openInAppBrowser error: $lordsE; url=$lordsUri');
      try {
        return await launchUrl(lordsUri, mode: LaunchMode.externalApplication);
      } catch (_) {
        return false;
      }
    }
  }

  String lordsDigitsOnly(String lordsS) =>
      lordsS.replaceAll(RegExp(r'[^0-9+]'), '');

  @override
  Widget build(BuildContext lordsContext) {
    final lordsDark =
        MediaQuery.of(lordsContext).platformBrightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: lordsDark ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: InAppWebView(
          initialSettings: InAppWebViewSettings(
            javaScriptEnabled: true,
            disableDefaultErrorPage: true,
            mediaPlaybackRequiresUserGesture: false,
            allowsInlineMediaPlayback: true,
            allowsPictureInPictureMediaPlayback: true,
            useOnDownloadStart: true,
            javaScriptCanOpenWindowsAutomatically: true,
            useShouldOverrideUrlLoading: true,
            supportMultipleWindows: true,
          ),
          initialUrlRequest:
          URLRequest(url: WebUri(widget.lordsExternalUrl)),
          onWebViewCreated: (lordsController) => lordsExternalController = lordsController,
          shouldOverrideUrlLoading: (lordsController, lordsAction) async {
            final lordsUri = lordsAction.request.url;
            if (lordsUri == null) return NavigationActionPolicy.ALLOW;

            if (lordsIsBareEmail(lordsUri)) {
              final lordsMailto = lordsToMailto(lordsUri);
              await lordsOpenMailInWeb(lordsMailto);
              return NavigationActionPolicy.CANCEL;
            }

            final lordsScheme = lordsUri.scheme.toLowerCase();

            if (lordsScheme == 'mailto') {
              await lordsOpenMailInWeb(lordsUri);
              return NavigationActionPolicy.CANCEL;
            }

            if (lordsScheme == 'tel') {
              await launchUrl(lordsUri,
                  mode: LaunchMode.externalApplication);
              return NavigationActionPolicy.CANCEL;
            }

            if (lordsIsPlatformLink(lordsUri)) {
              final lordsWeb = lordsNormalizeToHttp(lordsUri);

              final lordsHost =
              (lordsWeb.host.isNotEmpty ? lordsWeb.host : lordsUri.host).toLowerCase();
              final lordsIsSocial = lordsHost.endsWith('x.com') ||
                  lordsHost.endsWith('twitter.com') ||
                  lordsHost.endsWith('facebook.com') ||
                  lordsHost.startsWith('m.facebook.com') ||
                  lordsHost.endsWith('instagram.com') ||
                  lordsHost.endsWith('t.me') ||
                  lordsHost.endsWith('telegram.me') ||
                  lordsHost.endsWith('telegram.dog');

              if (lordsIsSocial) {
                await lordsOpenInBrowser(
                    lordsWeb.scheme == 'http' || lordsWeb.scheme == 'https'
                        ? lordsWeb
                        : lordsUri);
                return NavigationActionPolicy.CANCEL;
              }

              if (lordsWeb.scheme == 'http' || lordsWeb == lordsUri) {
                await lordsOpenInBrowser(lordsWeb);
              } else {
                try {
                  if (await canLaunchUrl(lordsUri)) {
                    await launchUrl(lordsUri,
                        mode: LaunchMode.externalApplication);
                  } else if (lordsWeb != lordsUri &&
                      (lordsWeb.scheme == 'http' || lordsWeb.scheme == 'https')) {
                    await lordsOpenInBrowser(lordsWeb);
                  }
                } catch (_) {}
              }
              return NavigationActionPolicy.CANCEL;
            }

            if (lordsScheme != 'http' && lordsScheme != 'https') {
              return NavigationActionPolicy.CANCEL;
            }

            return NavigationActionPolicy.ALLOW;
          },
          onCreateWindow: (lordsController, lordsRequest) async {
            final lordsUri = lordsRequest.request.url;
            if (lordsUri == null) return false;

            if (lordsIsBareEmail(lordsUri)) {
              final lordsMailto = lordsToMailto(lordsUri);
              await lordsOpenMailInWeb(lordsMailto);
              return false;
            }

            final lordsScheme = lordsUri.scheme.toLowerCase();

            if (lordsScheme == 'mailto') {
              await lordsOpenMailInWeb(lordsUri);
              return false;
            }

            if (lordsScheme == 'tel') {
              await launchUrl(lordsUri,
                  mode: LaunchMode.externalApplication);
              return false;
            }

            if (lordsIsPlatformLink(lordsUri)) {
              final lordsWeb = lordsNormalizeToHttp(lordsUri);

              final lordsHost =
              (lordsWeb.host.isNotEmpty ? lordsWeb.host : lordsUri.host).toLowerCase();
              final lordsIsSocial = lordsHost.endsWith('x.com') ||
                  lordsHost.endsWith('twitter.com') ||
                  lordsHost.endsWith('facebook.com') ||
                  lordsHost.startsWith('m.facebook.com') ||
                  lordsHost.endsWith('instagram.com') ||
                  lordsHost.endsWith('t.me') ||
                  lordsHost.endsWith('telegram.me') ||
                  lordsHost.endsWith('telegram.dog');

              if (lordsIsSocial) {
                await lordsOpenInBrowser(
                    lordsWeb.scheme == 'http' || lordsWeb.scheme == 'https'
                        ? lordsWeb
                        : lordsUri);
                return false;
              }

              if (lordsWeb.scheme == 'http' || lordsWeb.scheme == 'https') {
                await lordsOpenInBrowser(lordsWeb);
              } else {
                try {
                  if (await canLaunchUrl(lordsUri)) {
                    await launchUrl(lordsUri,
                        mode: LaunchMode.externalApplication);
                  } else if (lordsWeb != lordsUri &&
                      (lordsWeb.scheme == 'http' || lordsWeb.scheme == 'https')) {
                    await lordsOpenInBrowser(lordsWeb);
                  }
                } catch (_) {}
              }
              return false;
            }

            if (lordsScheme == 'http' || lordsScheme == 'https') {
              lordsController.loadUrl(urlRequest: URLRequest(url: lordsUri));
            }
            return false;
          },
          onDownloadStartRequest: (lordsController, lordsRequest) async {
            await lordsOpenInBrowser(lordsRequest.url);
          },
        ),
      ),
    );
  }
}

// ============================================================================
// LORDS_HELP (бывший PirateHelp)
// ============================================================================

class LORDS_HELP extends StatefulWidget {
  const LORDS_HELP({Key? lordsKey}) : super(key: lordsKey);

  @override
  State<LORDS_HELP> createState() => _LORDS_HELP_State();
}

class _LORDS_HELP_State extends State<LORDS_HELP>
    with WidgetsBindingObserver {
  InAppWebViewController? lordsHelpController;
  bool lordsLoading = true;

  @override
  Widget build(BuildContext lordsContext) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            InAppWebView(
              initialFile: 'assets/index.html',
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                supportZoom: false,
                disableHorizontalScroll: false,
                disableVerticalScroll: false,
              ),
              onWebViewCreated: (lordsController) =>
              lordsHelpController = lordsController,
              onLoadStart: (lordsController, lordsUrl) =>
                  setState(() => lordsLoading = true),
              onLoadStop: (lordsController, lordsUrl) async =>
                  setState(() => lordsLoading = false),
              onLoadError:
                  (lordsController, lordsUrl, lordsCode, lordsMessage) =>
                  setState(() => lordsLoading = false),
            ),
            if (lordsLoading) const LORDS_CROWN_LOADER(),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// LORDS_HELP_LITE (бывший PirateHelpLite)
// ============================================================================

class LORDS_HELP_LITE extends StatefulWidget {
  const LORDS_HELP_LITE({Key? lordsKey}) : super(key: lordsKey);

  @override
  State<LORDS_HELP_LITE> createState() => _LORDS_HELP_LITE_State();
}

class _LORDS_HELP_LITE_State extends State<LORDS_HELP_LITE> {
  InAppWebViewController? lordsLiteController;
  bool lordsLoading = true;

  @override
  Widget build(BuildContext lordsContext) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            InAppWebView(
              initialFile: 'assets/dream.html',
              initialSettings: InAppWebViewSettings(
                javaScriptEnabled: true,
                supportZoom: false,
                disableHorizontalScroll: false,
                disableVerticalScroll: false,
                transparentBackground: true,
                mediaPlaybackRequiresUserGesture: false,
                disableDefaultErrorPage: true,
                allowsInlineMediaPlayback: true,
                allowsPictureInPictureMediaPlayback: true,
                useOnDownloadStart: true,
                javaScriptCanOpenWindowsAutomatically: true,
              ),
              onWebViewCreated: (lordsController) =>
              lordsLiteController = lordsController,
              onLoadStart: (lordsController, lordsUrl) =>
                  setState(() => lordsLoading = true),
              onLoadStop: (lordsController, lordsUrl) async =>
                  setState(() => lordsLoading = false),
              onLoadError:
                  (lordsController, lordsUrl, lordsCode, lordsMessage) =>
                  setState(() => lordsLoading = false),
            ),
            if (lordsLoading)
              const Positioned.fill(
                child: IgnorePointer(
                  ignoring: true,
                  child: LORDS_CROWN_LOADER(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// LORDS_CASINO_TABLE (упомянутый, но не определённый в оригинале)
// ============================================================================



// ============================================================================
// main()
// ============================================================================

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();
  FirebaseMessaging.onBackgroundMessage(
      lordsBackgroundMessageHandler);

  if (Platform.isAndroid) {
    await InAppWebViewController.setWebContentsDebuggingEnabled(true);
  }
  tz_data.initializeTimeZones();

  runApp(
    p.MultiProvider(
      providers: [
        lordsAppsFlyerProvider,
      ],
      child: r.ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: const LORDS_SPLASH(),
        ),
      ),
    ),
  );
}