/// Public web pages the app links to. Their source is in web/ (privacy.html,
/// delete-account.html), and they are published with the web version on
/// GitHub Pages (see README.md, "Google Play"). Google Play needs both
/// addresses in the Play Console too, so keep them stable.
const webPagesBase = 'https://suvagiyaabhi111-tech.github.io/appro-test-web';

const privacyPolicyUrl = '$webPagesBase/privacy.html';

/// How to ask for an account and its data to be deleted (a Google Play rule
/// for apps that create accounts).
const deleteAccountUrl = '$webPagesBase/delete-account.html';
