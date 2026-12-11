// Text copied from the website's pages. Update both together.

class InfoDocument {
  final String title;
  final String updated;
  final String intro;

  /// Heading and paragraphs.
  final List<(String, List<String>)> sections;

  const InfoDocument(this.title, this.updated, this.intro, this.sections);
}

const communityGuidelines = InfoDocument(
  'Community Guidelines',
  'June 2026',
  'Rollin Community works best when members share useful updates, respect each other, protect their accounts, and keep discussions focused on the experience we are building together.',
  [
    (
      '1. Be Respectful',
      [
        'Treat other members, agents, and staff with courtesy. Healthy debate is welcome, but insults, harassment, intimidation, discriminatory language, or repeated unwanted contact may lead to moderation action.',
      ],
    ),
    (
      '2. Keep Content Relevant',
      [
        'Use posts, chat, announcements, and support areas for their intended purpose. Avoid flooding conversations, posting duplicate messages, hijacking topics, or using community spaces for unrelated promotion.',
      ],
    ),
    (
      '3. Share Accurate Information',
      [
        'Do not impersonate staff, agents, or other members. Avoid spreading misleading claims about events, rewards, account status, payments, promotions, or platform rules. When in doubt, check official announcements or ask support.',
      ],
    ),
    (
      '4. Protect Privacy and Security',
      [
        'Do not post private conversations, personal information, verification details, login credentials, one-time codes, wallet details, or payment information. Support will never ask you to reveal your password in a public channel.',
      ],
    ),
    (
      '5. Use Fair Play Standards',
      [
        'Do not exploit bugs, automate platform actions, manipulate rewards, coordinate abuse, or help others bypass rules. If you find a technical issue, report it through support instead of sharing instructions publicly.',
      ],
    ),
    (
      '6. Report Problems Responsibly',
      [
        'If you see abuse, suspicious activity, unsafe content, or account problems, contact support with clear details. Include screenshots or context when useful, but avoid publicly escalating personal disputes.',
      ],
    ),
    (
      '7. Moderation Actions',
      [
        'Staff may remove content, limit features, issue warnings, or suspend accounts when behavior harms the community or violates these guidelines. Serious abuse, fraud, threats, or security risks may result in immediate account restrictions.',
      ],
    ),
  ],
);

const privacyPolicy = InfoDocument(
  'Privacy Policy',
  'January 2026',
  'This policy explains what we collect, why we use it, how we protect it, and the choices you have when using Rollin Community.',
  [
    (
      '1. Information We Collect',
      [
        'We collect information you provide directly to us, including account details, profile information, verification details, messages to support, and content you choose to post or share in the community.',
        'We may also collect usage information such as device details, login activity, feature interactions, and basic technical data needed to keep the service stable.',
      ],
    ),
    (
      '2. How We Use Your Information',
      [
        'We use your information to provide, maintain, secure, and improve Rollin Community. This includes account access, community features, chat, posts, support, verification, notifications, and service troubleshooting.',
      ],
    ),
    (
      '3. Sharing and Disclosure',
      [
        'We do not sell your personal information. We may share limited information with service providers, administrators, or support teams when needed to operate the platform, meet legal requirements, prevent fraud, or protect community safety.',
      ],
    ),
    (
      '4. Security and Retention',
      [
        'We use reasonable technical and organizational safeguards to protect personal information. We keep information only as long as needed for platform operations, legal obligations, dispute resolution, and safety requirements.',
      ],
    ),
    (
      '5. Your Choices',
      [
        'You may update account details from your profile settings. You can contact support to request help with privacy questions, account access, or information correction.',
      ],
    ),
    (
      '6. Contact Us',
      [
        'If you have questions about this Privacy Policy or how your information is handled, please contact our support team.',
      ],
    ),
  ],
);

const termsOfService = InfoDocument(
  'Terms of Service',
  'January 2026',
  'These terms explain account responsibilities, acceptable use, community behavior, and how platform access may be managed.',
  [
    (
      '1. Acceptance of Terms',
      [
        'Please read these Terms of Service carefully before using Rollin Community. By accessing or using our services, you agree to be bound by these Terms. If you disagree with any part of the Terms, you may not access the service.',
      ],
    ),
    (
      '2. User Accounts',
      [
        'You are responsible for safeguarding the password and login details you use to access the service. You are also responsible for activity that occurs under your account.',
        'Account information should be accurate and kept current. We may require verification for certain roles, features, promotions, or community access.',
      ],
    ),
    (
      '3. Community Conduct',
      [
        'You agree to interact with other members respectfully and to avoid harassment, impersonation, spam, harmful content, or activity that disrupts the platform.',
      ],
    ),
    (
      '4. Prohibited Activities',
      [
        'You may not use the service for any illegal or unauthorized purpose. This includes attempting to bypass security, misuse private information, manipulate platform features, or interfere with other users.',
      ],
    ),
    (
      '5. Platform Changes and Availability',
      [
        'We may update, suspend, or remove features as the service evolves. We try to keep Rollin Community reliable, but access may occasionally be interrupted for maintenance, updates, or issues outside our control.',
      ],
    ),
    (
      '6. Account Actions',
      [
        'We may limit, suspend, or terminate access if an account violates these Terms, creates risk for the community, or is used in a way that harms the service.',
      ],
    ),
    (
      '7. Contact',
      [
        'If you have questions about these Terms, please contact our support team.',
      ],
    ),
  ],
);
