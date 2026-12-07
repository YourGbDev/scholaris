// Student showcase models, validator and profile-model extensions (0053).
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:scholaris/features/profile/models/applicant_profile.dart';
import 'package:scholaris/features/profile/models/portfolio.dart';
import 'package:scholaris/features/profile/models/portfolio_validator.dart';
import 'package:scholaris/features/profile/models/student_profile.dart';

void main() {
  const validator = PortfolioValidator();

  group('PortfolioLink / ShowcaseItem JSON', () {
    test('round-trip and equality', () {
      const link = PortfolioLink(label: 'GitHub', url: 'https://github.com/x');
      expect(PortfolioLink.fromJson(link.toJson()), link);
      const item = ShowcaseItem(
        type: ShowcaseItemType.organization,
        title: 'Robotics Club',
        subtitle: 'President',
        period: '2024–2026',
      );
      expect(item.toJson(), {
        'type': 'organization',
        'title': 'Robotics Club',
        'subtitle': 'President',
        'period': '2024–2026',
      });
      expect(ShowcaseItem.fromJson(item.toJson()), item);
    });

    test('lenient list decoders drop malformed entries', () {
      expect(
        portfolioLinksFromJson([
          {'label': 'A', 'url': 'https://a.ph'},
          {'label': 1, 'url': 'https://b.ph'},
          'junk',
          null,
        ]),
        const [PortfolioLink(label: 'A', url: 'https://a.ph')],
      );
      expect(portfolioLinksFromJson(null), isEmpty);
      expect(portfolioLinksFromJson({'label': 'x'}), isEmpty);
      expect(
        showcaseItemsFromJson([
          {'type': 'job', 'title': 'x'},
          {'type': 'project'},
          {'type': 'achievement', 'title': 'Dean\'s list', 'url': null},
        ]),
        const [
          ShowcaseItem(type: ShowcaseItemType.achievement, title: 'Dean\'s list'),
        ],
      );
    });
  });

  group('StudentProfile / ApplicantProfile showcase fields', () {
    test('rows without the new columns decode to safe defaults', () {
      final p = StudentProfile.fromJson({'id': 'u1'});
      expect(p.bio, isNull);
      expect(p.portfolioLinks, isEmpty);
      expect(p.showcaseItems, isEmpty);
      expect(p.discoverableBySponsors, isFalse);
      final a = ApplicantProfile.fromJson({'id': 'u1'});
      expect(a.bio, isNull);
      expect(a.portfolioLinks, isEmpty);
      expect(a.showcaseItems, isEmpty);
      expect(a.hasShowcase, isFalse);
    });

    test('rows with showcase columns decode', () {
      final row = {
        'id': 'u1',
        'bio': 'Future engineer',
        'portfolio_links': [
          {'label': 'GitHub', 'url': 'https://github.com/u1'},
        ],
        'showcase_items': [
          {'type': 'project', 'title': 'Tide sensor'},
        ],
        'discoverable_by_sponsors': true,
      };
      final p = StudentProfile.fromJson(row);
      expect(p.bio, 'Future engineer');
      expect(p.portfolioLinks.single.url, 'https://github.com/u1');
      expect(p.showcaseItems.single.type, ShowcaseItemType.project);
      expect(p.discoverableBySponsors, isTrue);
      final a = ApplicantProfile.fromJson(row);
      expect(a.hasShowcase, isTrue);
      expect(a.showcaseItems.single.title, 'Tide sensor');
    });

    test('toDbRow never writes showcase or opt-in columns', () {
      final p = StudentProfile.fromJson({
        'id': 'u1',
        'bio': 'x',
        'discoverable_by_sponsors': true,
      });
      final row = p.toDbRow();
      for (final key in [
        'bio',
        'portfolio_links',
        'showcase_items',
        'discoverable_by_sponsors',
      ]) {
        expect(row.containsKey(key), isFalse, reason: key);
      }
    });

    test('toJson round-trips the showcase', () {
      final p = StudentProfile(
        id: 'u1',
        portfolioLinks: const [PortfolioLink(label: 'L', url: 'https://l.ph')],
        showcaseItems: const [
          ShowcaseItem(type: ShowcaseItemType.achievement, title: 'Award'),
        ],
      );
      expect(StudentProfile.fromJson(p.toJson()), p);
    });
  });

  group('PortfolioValidator URLs (mirrors public.is_safe_https_url)', () {
    const good = [
      'https://github.com/example',
      'https://example.dev/work?tab=1#top',
      'https://www.behance.net/juan-dela-cruz',
      'https://drive.google.com/file/d/abc/view',
      'https://my-site.ph:8443/a',
    ];
    const bad = [
      'http://example.com',
      'javascript:alert(1)',
      'https://google.com@evil.example',
      'https://exa mple.com',
      'https://localhost/x',
      'https://example.com/"onmouseover',
      'https://example.com/<script>',
      'https://example.com/a\\b',
      'https://-bad.example.com',
      'ftp://example.com',
      'github.com/example',
      '',
    ];
    for (final url in good) {
      test('accepts $url', () => expect(validator.urlError(url), isNull));
    }
    for (final url in bad) {
      test('rejects "$url"', () => expect(validator.urlError(url), isNotNull));
    }

    test('rejects URLs over 300 characters', () {
      expect(
        validator.urlError('https://example.com/${'a' * 300}'),
        contains('300'),
      );
    });

    test('normalizes scheme case and whitespace', () {
      expect(validator.normalizeUrl('  HTTPS://Example.ph/A  '), 'https://Example.ph/A');
      expect(validator.urlError('HTTPS://example.ph'), isNull);
    });

    test('property: every accepted random URL is a safe https URL', () {
      final rnd = Random(53);
      const tokens = ['ab', 'x1', 'ph', '-', '.', '.', '@', '/', ' ', ':80',
        '<', '"', r'\', '?q=1', '#f', '%20', '\n', 'com'];
      const schemes = ['https://', 'http://', 'HTTPS://', 'javascript:', ''];
      var accepted = 0;
      for (var i = 0; i < 4000; i++) {
        final tail = List.generate(
          1 + rnd.nextInt(8),
          (_) => tokens[rnd.nextInt(tokens.length)],
        ).join();
        final candidate = schemes[rnd.nextInt(schemes.length)] + tail;
        if (validator.urlError(candidate) != null) continue;
        accepted++;
        final url = validator.normalizeUrl(candidate);
        expect(url, startsWith('https://'));
        expect(url, isNot(matches(RegExp(r'[\s<>"\\]'))));
        final host = url.substring(8).split(RegExp(r'[/?#]')).first;
        expect(host, isNot(contains('@')), reason: url);
        expect(host, contains('.'), reason: url);
      }
      expect(accepted, greaterThan(0));
    });
  });

  group('PortfolioValidator showcase', () {
    test('valid showcase passes', () {
      final errors = validator.validate(
        bio: 'Hi',
        links: const [PortfolioLink(label: 'GitHub', url: 'https://github.com/x')],
        items: const [
          ShowcaseItem(type: ShowcaseItemType.project, title: 'App', url: 'https://x.ph'),
        ],
      );
      expect(errors.isValid, isTrue);
    });

    test('limits match the database', () {
      expect(validator.bioError('x' * kMaxBioLength), isNull);
      expect(validator.bioError('x' * (kMaxBioLength + 1)), isNotNull);
      expect(validator.bioError('line one\nline two'), isNull);
      final links = List.generate(
        kMaxPortfolioLinks + 1,
        (i) => PortfolioLink(label: 'L$i', url: 'https://e$i.example.ph'),
      );
      expect(validator.validate(links: links).linksLimit, isNotNull);
      final items = List.generate(
        kMaxShowcaseItems + 1,
        (_) => const ShowcaseItem(type: ShowcaseItemType.achievement, title: 'x'),
      );
      expect(validator.validate(items: items).itemsLimit, isNotNull);
      expect(
        validator.linkErrors(PortfolioLink(label: 'x' * 41, url: 'https://a.ph')).label,
        isNotNull,
      );
      expect(validator.linkErrors(const PortfolioLink(label: ' ', url: 'https://a.ph')).label, isNotNull);
      final item = validator.itemErrors(
        ShowcaseItem(
          type: ShowcaseItemType.project,
          title: 'x' * 81,
          subtitle: 'x' * 121,
          period: 'x' * 41,
          url: 'http://a.ph',
        ),
      );
      expect([item.title, item.subtitle, item.period, item.url], everyElement(isNotNull));
    });

    test('normalize trims and nulls blank optional fields', () {
      final clean = validator.normalize(
        bio: '   ',
        links: const [PortfolioLink(label: ' GitHub ', url: ' HTTPS://github.com/x ')],
        items: const [
          ShowcaseItem(type: ShowcaseItemType.project, title: ' App ', subtitle: ' ', period: '', url: ' '),
        ],
      );
      expect(clean.bio, isNull);
      expect(clean.links.single, const PortfolioLink(label: 'GitHub', url: 'https://github.com/x'));
      expect(clean.items.single, const ShowcaseItem(type: ShowcaseItemType.project, title: 'App'));
    });
  });

  group('Sponsor opt-in (RA 10173)', () {
    final now = DateTime(2026, 12, 7);
    test('null birth date fails closed', () {
      expect(validator.canOptInToSponsors(null, now: now), isFalse);
      expect(validator.sponsorOptInError(null, now: now), isNotNull);
    });
    test('18th birthday today is allowed; the day before is not', () {
      expect(validator.canOptInToSponsors(DateTime(2008, 12, 7), now: now), isTrue);
      expect(validator.canOptInToSponsors(DateTime(2008, 12, 8), now: now), isFalse);
      expect(validator.sponsorOptInError(DateTime(2008, 12, 8), now: now), contains('18'));
      expect(validator.sponsorOptInError(DateTime(2000, 1, 1), now: now), isNull);
    });
  });
}
