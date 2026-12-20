import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reelstory_studio/main.dart';
import 'package:reelstory_studio/models/models.dart';
import 'package:reelstory_studio/screens/settings_screen.dart';
import 'package:reelstory_studio/services/api_client.dart';
import 'package:reelstory_studio/services/share_receiver_service.dart';
import 'package:reelstory_studio/services/update_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ShareReceiverService auto-detects Instagram, TikTok, and YouTube Shorts',
      () {
    final igUrl = ShareReceiverService.extractUrl(
      'Check out this reel! https://www.instagram.com/reel/C8Test123/?igsh=abc.',
    );
    expect(igUrl, 'https://www.instagram.com/reel/C8Test123/?igsh=abc');
    expect(
      ShareReceiverService.detectPlatform(igUrl),
      VideoPlatform.instagram,
    );

    final ttUrl = ShareReceiverService.extractUrl(
      'Look at this TikTok https://vm.tiktok.com/ZM8AbCdEf/!',
    );
    expect(ttUrl, 'https://vm.tiktok.com/ZM8AbCdEf/');
    expect(
      ShareReceiverService.detectPlatform(ttUrl),
      VideoPlatform.tiktok,
    );

    final ytUrl = ShareReceiverService.extractUrl(
      'OMG https://youtube.com/shorts/dQw4w9WgXcQ?feature=share)',
    );
    expect(ytUrl, 'https://youtube.com/shorts/dQw4w9WgXcQ?feature=share');
    expect(
      ShareReceiverService.detectPlatform(ytUrl),
      VideoPlatform.youtubeShorts,
    );

    expect(ShareReceiverService.extractUrl('plain text with no url'), isNull);
  });

  test('Master AI prompt generator includes topic and unlimited rule', () {
    final prompt = ReelStoryApiClient.buildMasterAiPrompt(
      topic: 'Locked inside an elevator at 2 AM',
      tone: 'horror',
      characters: [
        CharacterDraft(name: 'Maya', gender: 'female', side: 'left'),
        CharacterDraft(name: 'Alex', gender: 'male', side: 'right'),
      ],
    );
    expect(prompt, contains('Locked inside an elevator at 2 AM'));
    expect(prompt, contains('NO message limit'));
    expect(prompt, contains('"characters"'));
    expect(prompt, contains('"lines"'));
  });

  test('UpdateService.compareVersions compares semantic versions accurately', () {
    expect(UpdateService.compareVersions('v1.2.0', '1.1.0'), greaterThan(0));
    expect(UpdateService.compareVersions('1.0.2', '1.0.10'), lessThan(0));
    expect(UpdateService.compareVersions('v1.2.0', '1.2.0+3'), equals(0));
  });

  test('JobItem.fromJson parses completed backend job record', () {
    final job = JobItem.fromJson({
      'job_id': 'job_001',
      'mode': 'continue_reel',
      'status': 'completed',
      'progress': 100,
      'stage': 'Completed',
      'theme': 'imessage',
      'title': 'Maya',
      'output_video_url': '/outputs/job_001.mp4',
      'created_at': '2026-12-20T00:00:00Z',
      'updated_at': '2026-12-20T00:01:00Z',
    });

    expect(job.jobId, 'job_001');
    expect(job.isCompleted, isTrue);
    expect(job.progress, 100);
    expect(job.outputVideoUrl, '/outputs/job_001.mp4');
  });

  testWidgets('ReelStoryApp navigates all 5 tabs and detects shared TikTok URL',
      (WidgetTester tester) async {
    const channel = MethodChannel('reelstory/share');
    final receiver = ShareReceiverService(channel: channel);

    await tester.pumpWidget(
      ReelStoryApp(
        shareReceiver: receiver,
        checkUpdatesOnStart: false,
        autoStartOnSharedLink: false,
        enableBackgroundServices: false,
      ),
    );
    await tester.pump();

    expect(find.text('ReelStory Studio'), findsOneWidget);
    expect(find.text('Continue Any Short Video'), findsOneWidget);

    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'reelstory/share',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall(
          'onSharedText',
          'https://vm.tiktok.com/ZM9SharedClip/',
        ),
      ),
      (_) {},
    );
    await tester.pump();

    expect(find.text('https://vm.tiktok.com/ZM9SharedClip/'), findsOneWidget);
    expect(find.text('Detected: TikTok'), findsOneWidget);

    // Create Story tab (with Copy AI Prompt button!)
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(find.text('Create Story from Prompt'), findsOneWidget);
    expect(find.text('Copy AI Prompt'), findsOneWidget);

    // Parkour tab
    await tester.tap(find.text('Parkour'));
    await tester.pump();
    expect(find.text('Minecraft Parkour Clips'), findsOneWidget);

    // Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('Studio Settings'), findsOneWidget);
    final settingsScrollable = find
        .descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Check Updates'),
      300,
      scrollable: settingsScrollable,
    );
    expect(find.text('Check Updates'), findsOneWidget);

    receiver.dispose();
  });
}
