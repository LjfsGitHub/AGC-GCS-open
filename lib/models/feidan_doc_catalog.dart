/// 飞蛋文档中心 BookStack 目录（由 scrape 脚本生成 JSON 加载）。
class FeidanDocCatalog {
  const FeidanDocCatalog({
    required this.updatedAt,
    required this.source,
    required this.categories,
    required this.books,
  });

  final String updatedAt;
  final String source;
  final List<FeidanDocCategory> categories;
  final List<FeidanDocBook> books;

  factory FeidanDocCatalog.fromJson(Map<String, dynamic> json) {
    final categoriesJson = json['categories'] as List<dynamic>? ?? [];
    final booksJson = json['books'] as List<dynamic>? ?? [];
    return FeidanDocCatalog(
      updatedAt: json['updatedAt'] as String? ?? '',
      source: json['source'] as String? ?? '',
      categories: categoriesJson
          .map((e) => FeidanDocCategory.fromJson(e as Map<String, dynamic>))
          .toList(),
      books: booksJson
          .map((e) => FeidanDocBook.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'updatedAt': updatedAt,
        'source': source,
        'categories': categories.map((e) => e.toJson()).toList(),
        'books': books.map((e) => e.toJson()).toList(),
      };
}

class FeidanDocCategory {
  const FeidanDocCategory({
    required this.id,
    required this.label,
    required this.books,
  });

  final String id;
  final String label;
  final List<FeidanDocBook> books;

  factory FeidanDocCategory.fromJson(Map<String, dynamic> json) {
    final booksJson = json['books'] as List<dynamic>? ?? [];
    return FeidanDocCategory(
      id: json['id'] as String? ?? 'other',
      label: json['label'] as String? ?? '',
      books: booksJson
          .map((e) => FeidanDocBook.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'books': books.map((e) => e.toJson()).toList(),
      };
}

class FeidanDocBook {
  const FeidanDocBook({
    required this.slug,
    required this.title,
    required this.url,
    required this.category,
    required this.pages,
  });

  final String slug;
  final String title;
  final String url;
  final String category;
  final List<FeidanDocPage> pages;

  factory FeidanDocBook.fromJson(Map<String, dynamic> json) {
    final pagesJson = json['pages'] as List<dynamic>? ?? [];
    return FeidanDocBook(
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      category: json['category'] as String? ?? 'other',
      pages: pagesJson
          .map((e) => FeidanDocPage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'title': title,
        'url': url,
        'category': category,
        'pages': pages.map((e) => e.toJson()).toList(),
      };
}

class FeidanDocPage {
  const FeidanDocPage({
    required this.title,
    required this.url,
  });

  final String title;
  final String url;

  factory FeidanDocPage.fromJson(Map<String, dynamic> json) {
    return FeidanDocPage(
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'url': url,
      };
}

/// 应用内附加教程条目（非文档中心）。
class LocalTutorialItem {
  const LocalTutorialItem({
    required this.title,
    required this.subtitle,
    required this.kind,
    this.assetPath,
    this.externalUrl,
  });

  final String title;
  final String subtitle;
  final LocalTutorialKind kind;
  final String? assetPath;
  final String? externalUrl;
}

enum LocalTutorialKind {
  markdownAsset,
  externalUrl,
}
