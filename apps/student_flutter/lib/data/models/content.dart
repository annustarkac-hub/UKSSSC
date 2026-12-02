import 'localized.dart';

class ExamStream {
  const ExamStream({
    required this.id,
    required this.name,
    required this.recruitmentName,
    required this.postName,
    required this.notificationNumber,
    required this.notificationDate,
    required this.hasVerifiedPattern,
    required this.isSynthetic,
    required this.status,
  });
  final String id, name, recruitmentName, postName, status;
  final String? notificationNumber, notificationDate;
  final bool hasVerifiedPattern, isSynthetic;
  factory ExamStream.fromJson(Map<String, dynamic> j) => ExamStream(
    id: '${j['id']}',
    name: '${j['name']}',
    recruitmentName: '${j['recruitment_name']}',
    postName: '${j['post_name']}',
    notificationNumber: j['notification_number'] as String?,
    notificationDate: j['notification_date'] as String?,
    hasVerifiedPattern: j['active_pattern_version_id'] != null,
    isSynthetic: j['is_synthetic'] == true,
    status: '${j['status']}',
  );
}

class StreamSectionRef {
  const StreamSectionRef(this.id, this.key, this.name);
  final String id, key;
  final LocalizedText name;
  factory StreamSectionRef.fromJson(Map<String, dynamic> j) => StreamSectionRef('${j['id']}', '${j['key']}', LocalizedText.fromJson(j['name']));
}

class TopicRef {
  const TopicRef(this.id, this.parentId, this.sectionId, this.name);
  final String id;
  final String? parentId, sectionId;
  final LocalizedText name;
  factory TopicRef.fromJson(Map<String, dynamic> j) =>
      TopicRef('${j['id']}', j['parent_id'] as String?, j['stream_section_id'] as String?, LocalizedText.fromJson(j['name']));
}

class Note {
  const Note({
    required this.id,
    required this.streamId,
    required this.topicId,
    required this.title,
    required this.body,
    required this.language,
    required this.version,
    required this.publishedAt,
    required this.lastReviewedAt,
    required this.sourceTitle,
    required this.sourceLocator,
    required this.isSynthetic,
  });
  final String id, streamId, title, body, language;
  final String? topicId, sourceTitle, sourceLocator;
  final int version;
  final DateTime? publishedAt, lastReviewedAt;
  final bool isSynthetic;

  factory Note.fromJson(Map<String, dynamic> j) {
    final src = j['sources'] is Map ? j['sources'] as Map : const {};
    return Note(
      id: '${j['id']}',
      streamId: '${j['stream_id']}',
      topicId: j['topic_id'] as String?,
      title: '${j['title']}',
      body: '${j['body_markdown']}',
      language: '${j['language'] ?? 'hi'}',
      version: (j['version'] as num?)?.toInt() ?? 1,
      publishedAt: j['published_at'] is String ? DateTime.parse(j['published_at'] as String) : null,
      lastReviewedAt: j['last_reviewed_at'] is String ? DateTime.parse(j['last_reviewed_at'] as String) : null,
      sourceTitle: (src['title'] ?? j['source_title']) as String?,
      sourceLocator: j['source_locator'] as String?,
      isSynthetic: j['is_synthetic'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'stream_id': streamId,
    'topic_id': topicId,
    'title': title,
    'body_markdown': body,
    'language': language,
    'version': version,
    'published_at': publishedAt?.toIso8601String(),
    'last_reviewed_at': lastReviewedAt?.toIso8601String(),
    'source_title': sourceTitle,
    'source_locator': sourceLocator,
    'is_synthetic': isSynthetic,
  };
}

class Profile {
  const Profile({required this.id, required this.displayName, required this.district, required this.preferredLanguage});
  final String id, displayName, preferredLanguage;
  final String? district;
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: '${j['id']}',
    displayName: '${j['display_name']}',
    district: j['district'] as String?,
    preferredLanguage: '${j['preferred_language'] ?? 'hi'}',
  );
}

class AttemptSummary {
  const AttemptSummary({
    required this.id,
    required this.streamId,
    required this.mode,
    required this.status,
    required this.score,
    required this.maxScore,
    required this.submittedAt,
    required this.createdAt,
  });
  final String id, streamId, mode, status;
  final String? score, maxScore;
  final DateTime? submittedAt;
  final DateTime createdAt;
  factory AttemptSummary.fromJson(Map<String, dynamic> j) => AttemptSummary(
    id: '${j['id']}',
    streamId: '${j['stream_id']}',
    mode: '${j['mode']}',
    status: '${j['status']}',
    score: j['score']?.toString(),
    maxScore: j['max_score']?.toString(),
    submittedAt: j['submitted_at'] is String ? DateTime.parse(j['submitted_at'] as String) : null,
    createdAt: DateTime.parse('${j['created_at']}'),
  );
}
