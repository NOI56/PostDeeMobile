import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';

void main() {
  test('AI caption audio upload serializes its narrow purpose', () {
    expect(
      const CreateUploadRequest(
        fileName: 'postdee-ai-edit.m4a',
        contentType: 'audio/mp4',
        sizeBytes: 1024,
        purpose: 'ai-edit-audio',
      ).toJson(),
      containsPair('purpose', 'ai-edit-audio'),
    );
  });
}
