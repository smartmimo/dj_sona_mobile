class MediaItemExtras {
  final String streamUrl;
  final String? publishedTimeString;
  final String? viewsString;
  final String? spotifyId;
  final int fileSize;

  MediaItemExtras({
    required this.streamUrl,
    this.publishedTimeString,
    this.viewsString,
    this.spotifyId,
    required this.fileSize,
  });

  factory MediaItemExtras.fromJson(Map<String, dynamic> json) {
    return MediaItemExtras(
      streamUrl: json['streamUrl'],
      publishedTimeString: json['publishedTimeString'],
      viewsString: json['viewsString'],
      fileSize: json['fileSize'],
      spotifyId: json['spotifyId'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "streamUrl": streamUrl,
      "publishedTimeString": publishedTimeString,
      "viewsString": viewsString,
      "fileSize": fileSize,
      "spotifyId": spotifyId,
    };
  }

  MediaItemExtras copyWith({
    String? streamUrl,
    String? publishedTimeString,
    String? viewsString,
    int? fileSize,
    String? spotifyId,
  }) {
    return MediaItemExtras(
      streamUrl: streamUrl ?? this.streamUrl,
      fileSize: fileSize ?? this.fileSize,
      publishedTimeString: publishedTimeString ?? this.publishedTimeString,
      viewsString: viewsString ?? this.viewsString,
      spotifyId: spotifyId ?? this.spotifyId,
    );
  }
}
