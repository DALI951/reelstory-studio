import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reelstory_studio/main.dart';
import 'package:reelstory_studio/models/models.dart';
import 'package:reelstory_studio/services/share_receiver_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ShareReceiverService.extractUrl parses Instagram Reel links from text', () {
    expect(
      ShareReceiverService.extractUrl(
        'Check out this reel! https://www.instagram.com/reel/C8Test123/?igsh=abc',
      ),
      'https://www.instagram.com/reel/C8Test123/?igsh=abc',
    );
    expect(ShareReceiverService.extractUrl('plain text with no url'), isNull);
    expect(ShareReceiverService.extractUrl(''), isNull);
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

  testWidgets('ReelStoryApp navigates tabs and receives shared Reel URL',
      (WidgetTester tester) async {
    const channel = MethodChannel('reelstory/share');
    final receiver = ShareReceiverService(channel: channel);

    await tester.pumpWidget(ReelStoryApp(shareReceiver: receiver));
    await tester.pump();

    expect(find.text('ReelStory Studio'), findsOneWidget);
    expect(find.text('Continue an Instagram Reel'), findsOneWidget);

    // Simulate Android MethodChannel("reelstory/share") delivering a shared Reel link
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'reelstory/share',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall(
          'onSharedText',
          'https://www.instagram.com/reel/C9SharedFromAndroid/',
        ),
      ),
      (_) {},
    );
    await tester.pump();

    expect(
      find.text('https://www.instagram.com/reel/C9SharedFromAndroid/'),
      findsOneWidget,
    );

    // Switch to Create Story tab
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(find.text('Create Story from Prompt'), findsOneWidget);

    // Switch to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('Studio Settings'), findsOneWidget);

    receiver.dispose();
  });
}
