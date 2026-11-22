import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Notes the web pages the app opens instead of opening a browser.
class FakeUrlLauncher extends Fake with MockPlatformInterfaceMixin implements UrlLauncherPlatform {
  final opened = <String>[];

  /// False: like a phone without a browser, nothing opens.
  bool works = true;

  /// Uses a new fake for the rest of the test.
  static FakeUrlLauncher install() {
    final previous = UrlLauncherPlatform.instance;
    final fake = FakeUrlLauncher();
    UrlLauncherPlatform.instance = fake;
    addTearDown(() => UrlLauncherPlatform.instance = previous);
    return fake;
  }

  @override
  Future<bool> canLaunch(String url) async => works;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    if (!works) return false;
    opened.add(url);
    return true;
  }
}
