class MediaItemExtras {
  final String streamUrl;
  final String? publishedTimeString;
  final String? viewsString;
  final int fileSize;

  MediaItemExtras({
    required this.streamUrl,
    this.publishedTimeString,
    this.viewsString,
    required this.fileSize,
  });

  factory MediaItemExtras.fromJson(Map<String, dynamic> json) {
    return MediaItemExtras(
      streamUrl: json['streamUrl'],
      publishedTimeString: json['publishedTimeString'],
      viewsString: json['viewsString'],
      fileSize: json['fileSize'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      "streamUrl": streamUrl,
      "publishedTimeString": publishedTimeString,
      "viewsString": viewsString,
      "fileSize": fileSize,
    };
  }

  MediaItemExtras copyWith({
    String? streamUrl,
    String? publishedTimeString,
    String? viewsString,
    int? originalIndex,
    int? shuffledIndex,
    int? fileSize,
  }) {
    return MediaItemExtras(
      streamUrl: streamUrl ?? this.streamUrl,
      fileSize: fileSize ?? this.fileSize,
      publishedTimeString: publishedTimeString ?? this.publishedTimeString,
      viewsString: viewsString ?? this.viewsString,
    );
  }
}
