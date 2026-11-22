import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logic/links.dart';
import 'scope.dart';
import 'theme.dart';

/// Opens one of the app's web pages in the phone's browser, at the part in
/// the app's language (each page has an English and a Gujarati part).
Future<void> openWebPage(BuildContext context, String url) async {
  final t = context.t;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final uri = Uri.parse('$url#${context.lang.code}');
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened) messenger?.showSnackBar(SnackBar(content: Text(t.linkFailed)));
}

/// The ⋮ menu in the header of the owner's and the workers' screens:
/// privacy policy, account deletion (both required by Google Play) and
/// sign out.
class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget item(IconData icon, String label) => Row(
      children: [
        Icon(icon, color: AppColors.muted),
        const SizedBox(width: 12),
        Flexible(child: Text(label)),
      ],
    );
    return PopupMenuButton<String>(
      tooltip: t.menu,
      icon: const Icon(Icons.more_vert, color: Colors.white),
      onSelected: (value) {
        switch (value) {
          case 'privacy':
            openWebPage(context, privacyPolicyUrl);
          case 'delete':
            openWebPage(context, deleteAccountUrl);
          case 'signout':
            context.auth.signOut();
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(value: 'privacy', child: item(Icons.privacy_tip_outlined, t.privacyPolicy)),
        PopupMenuItem(value: 'delete', child: item(Icons.person_remove_outlined, t.deleteAccount)),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'signout', child: item(Icons.logout, t.signOut)),
      ],
    );
  }
}
