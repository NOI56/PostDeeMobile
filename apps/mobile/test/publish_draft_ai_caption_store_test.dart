import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_draft.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_store.dart';

// Pre-release review 2026-12-10: a draft keeps the post's latest AI caption
// answer, so captions already paid for survive the phone closing the app
// before the seller picks one. The field is optional: drafts saved by earlier
// builds load without it, a damaged value never hides the draft, and the
// manifest version stays, so earlier builds read new drafts as before.

const _owner = 'owner-a';

const _answer = PublishDraftAiCaptionResult(
  choices: ['First choice #shop', 'Second choice', 'Third choice'],
  platformCaptions: {'YOUTUBE_SHORTS': 'YouTube words', 'TIKTOK': 'TikTok'},
  seoKeywords: ['keyword'],
  youtubeTitle: 'A title',
  creditsUsed: 2,
  inputFit: '[2048,"guide","th",false]',
);

void main() {
  late Directory root;
  late File video;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('postdee-draft-ai-test-');
    video = File('${root.path}/clip.mp4')
      ..writeAsBytesSync(List.generate(2048, (i) => i % 251));
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
  });

  FilePublishDraftStore store() => FilePublishDraftStore(
        rootDirectory: Directory('${root.path}/drafts/$_owner'),
        ownerRootBoundary: Directory('${root.path}/drafts'),
        ownerUserId: _owner,
      );

  File manifestOf(String id) =>
      File('${root.path}/drafts/$_owner/$id/manifest.json');

  Map<String, dynamic> readManifest(String id) =>
      jsonDecode(manifestOf(id).readAsStringSync()) as Map<String, dynamic>;

  void writeManifest(String id, Map<String, dynamic> manifest) =>
      manifestOf(id).writeAsStringSync(jsonEncode(manifest), flush: true);

  PublishDraftSaveRequest request({PublishDraftAiCaptionResult? answer}) =>
      PublishDraftSaveRequest(
        id: 'draft-1',
        createdAt: DateTime.utc(2026, 12, 10, 1),
        updatedAt: DateTime.utc(2026, 12, 10, 2),
        videoFile: video,
        videoName: 'clip.mp4',
        videoSizeBytes: video.lengthSync(),
        caption: '',
        aiGuidance: 'guide',
        watermarkEnabled: false,
        platformApiValues: const {'TIKTOK'},
        aiCaptionResult: answer,
      );

  void expectAnswer(PublishDraftAiCaptionResult? read) {
    expect(read, isNotNull);
    expect(read!.choices, _answer.choices);
    expect(read.platformCaptions, _answer.platformCaptions);
    expect(read.seoKeywords, _answer.seoKeywords);
    expect(read.youtubeTitle, _answer.youtubeTitle);
    expect(read.creditsUsed, _answer.creditsUsed);
    expect(read.inputFit, _answer.inputFit);
  }

  test('the answer is saved with the draft and read back', () async {
    final drafts = store();
    final saved = await drafts.saveDraft(request(answer: _answer));
    expectAnswer(saved.aiCaptionResult);
    expectAnswer((await drafts.loadDraft('draft-1'))!.aiCaptionResult);
    expectAnswer((await drafts.listDrafts()).single.aiCaptionResult);
    final manifest = readManifest('draft-1');
    expect(manifest['version'], publishDraftManifestVersion);
    expect(manifest['aiCaptionResult'], _answer.toJson());
  });

  test('a draft without an answer writes no key and reads none', () async {
    final drafts = store();
    await drafts.saveDraft(request());
    expect(readManifest('draft-1').containsKey('aiCaptionResult'), isFalse);
    expect((await drafts.loadDraft('draft-1'))!.aiCaptionResult, isNull);
  });

  test('a draft saved by an earlier build loads without the answer',
      () async {
    final drafts = store();
    await drafts.saveDraft(request(answer: _answer));
    final manifest = readManifest('draft-1')..remove('aiCaptionResult');
    writeManifest('draft-1', manifest);
    final read = await drafts.loadDraft('draft-1');
    expect(read, isNotNull);
    expect(read!.aiCaptionResult, isNull);
    expect(read.aiGuidance, 'guide');
  });

  test('a damaged answer reads as none and keeps the draft', () async {
    final drafts = store();
    await drafts.saveDraft(request(answer: _answer));
    for (final damaged in <Object?>[
      'not a map',
      {'choices': 'one', 'creditsUsed': 1, 'inputFit': 'x'},
      {'choices': [1], 'creditsUsed': 1, 'inputFit': 'x'},
      {'choices': ['a'], 'creditsUsed': -1, 'inputFit': 'x'},
      {'choices': ['a'], 'creditsUsed': 1},
      {'choices': <String>[], 'creditsUsed': 1, 'inputFit': 'x'},
      {
        'choices': ['a'],
        'platformCaptions': {'TIKTOK': 3},
        'creditsUsed': 1,
        'inputFit': 'x'
      },
    ]) {
      final manifest = readManifest('draft-1')..['aiCaptionResult'] = damaged;
      writeManifest('draft-1', manifest);
      final read = await drafts.loadDraft('draft-1');
      expect(read, isNotNull, reason: '$damaged');
      expect(read!.aiCaptionResult, isNull, reason: '$damaged');
    }
  });

  test('the answer is not media: the fingerprint ignores it', () async {
    final drafts = store();
    final without = await drafts.saveDraft(request());
    final withAnswer = await drafts.saveDraft(request(answer: _answer));
    expect(withAnswer.mediaContentFingerprint, without.mediaContentFingerprint);
    expect(withAnswer.submissionRequestId, without.submissionRequestId);
  });
}
