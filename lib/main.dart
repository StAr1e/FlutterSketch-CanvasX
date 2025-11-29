import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart';
import 'package:device_preview/device_preview.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:xml/xml.dart' as xml;


void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    DevicePreview(
      enabled: !kReleaseMode,
      builder: (context) => const StrokeFillDemoWrapper(),
    ),
  );
}

class StrokeFillDemoWrapper extends StatelessWidget {
  const StrokeFillDemoWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      useInheritedMediaQuery: true,
      locale: DevicePreview.locale(context),
      builder: DevicePreview.appBuilder,
      title: 'Qazi',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        fontFamily: 'Roboto', 
      ),
      debugShowCheckedModeBanner: false,
      home: const StrokeFillSyncDemo(),
    );
  }
}

class SvgPathData {
  final Path path;
  final double length;
  final Color strokeColor;
  final double strokeWidth;
  final Color? fillColor;
  final bool closed;
  final bool hidden;

  SvgPathData({
    required this.path,
    required this.length,
    required this.strokeColor,
    required this.strokeWidth,
    this.fillColor,
    required this.closed,
    this.hidden = false,
  });

  SvgPathData copyWith({bool? hidden}) {
    return SvgPathData(
      path: path,
      length: length,
      strokeColor: strokeColor,
      strokeWidth: strokeWidth,
      fillColor: fillColor,
      closed: closed,
      hidden: hidden ?? this.hidden,
    );
  }
}

class StrokeFillSyncDemo extends StatefulWidget {
  const StrokeFillSyncDemo({super.key});
  @override
  _StrokeFillSyncDemoState createState() => _StrokeFillSyncDemoState();
}

class _StrokeFillSyncDemoState extends State<StrokeFillSyncDemo> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  List<SvgPathData> svgPaths = [];
  double totalLength = 0;
  bool ready = false;

  final String assetSvg = 'assets/qq.svg';
  final Map<String, Map<String, String>> cssClassStyles = {};

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8), 
      lowerBound: 0.0,
      upperBound: 1.0,
    );

    _loadSvgPaths().then((_) {
      if (svgPaths.isNotEmpty) {
        totalLength = svgPaths.fold(0.0, (a, b) => a + b.length);
        _controller.forward();
      }
      setState(() => ready = true);
    }).catchError((e, st) {
      debugPrint("FATAL ERROR: Could not load asset '$assetSvg'. Details: $e");
      setState(() => ready = true);
    });
  }

 
  void _parseStyleBlock(String styleContent) {
    final classRe = RegExp(r'\.([A-Za-z0-9_\-]+)\s*\{([^}]*)\}', multiLine: true);
    for (final m in classRe.allMatches(styleContent)) {
      final className = m.group(1);
      final body = m.group(2);
      if (className != null && body != null) {
        final map = <String, String>{};
        for (final part in body.split(';')) {
          final kv = part.split(':');
          if (kv.length >= 2) {
            final k = kv[0].trim();
            final v = kv.sublist(1).join(':').trim();
            if (k.isNotEmpty && v.isNotEmpty) map[k] = v;
          }
        }
        cssClassStyles[className] = map;
      }
    }
  }

  Map<String, String> _parseStyle(String? style) {
    if (style == null) return {};
    final Map<String, String> out = {};
    for (final part in style.split(';')) {
      final kv = part.split(':');
      if (kv.length >= 2) {
        final k = kv[0].trim();
        final v = kv.sublist(1).join(':').trim();
        if (k.isNotEmpty && v.isNotEmpty) out[k] = v;
      }
    }
    return out;
  }

  String? _getInheritedAttribute(xml.XmlElement node, String name) {
    xml.XmlElement? cur = node;
    while (cur != null) {
      final attr = cur.getAttribute(name);
      if (attr != null && attr.isNotEmpty) return attr;
      final style = cur.getAttribute('style');
      if (style != null && style.isNotEmpty) {
        final map = _parseStyle(style);
        if (map.containsKey(name)) return map[name];
      }
      final parent = cur.parent;
      cur = (parent is xml.XmlElement) ? parent : null;
    }
    return null;
  }

  Color? _parseColor(String? s) {
    if (s == null) return null;
    var str = s.trim().toLowerCase();
    if (str.isEmpty || str == 'none' || str == 'transparent') return null;

    const named = {'black': Color(0xFF000000), 'white': Color(0xFFFFFFFF), 'red': Color(0xFFFF0000)};
    if (named.containsKey(str)) return named[str];

    final rgbRe = RegExp(r'rgba?\s*\(\s*([0-9.\s,%]+)\s*,\s*([0-9.\s,%]+)\s*,\s*([0-9.\s,%]+)(?:\s*,\s*([0-9.\s%]+))?\s*\)');
    final rgbMatch = rgbRe.firstMatch(str);
    if (rgbMatch != null) {
      double parseComponent(String v) {
        v = v.trim();
        if (v.endsWith('%')) return (double.tryParse(v.replaceAll('%', '').trim()) ?? 0.0) * 2.55;
        return double.tryParse(v) ?? 0.0;
      }
      final r = parseComponent(rgbMatch.group(1) ?? '0').clamp(0.0, 255.0).toInt();
      final g = parseComponent(rgbMatch.group(2) ?? '0').clamp(0.0, 255.0).toInt();
      final b = parseComponent(rgbMatch.group(3) ?? '0').clamp(0.0, 255.0).toInt();
      double a = 1.0;
      if (rgbMatch.group(4) != null) {
        final av = rgbMatch.group(4)!.trim();
        a = av.endsWith('%')
          ? (double.tryParse(av.replaceAll('%', '').trim()) ?? 100.0) / 100.0
          : double.tryParse(av) ?? 1.0;
      }
      final ai = (a.clamp(0.0, 1.0) * 255).round();
      return Color((ai << 24) | (r << 16) | (g << 8) | b);
    }

    str = str.replaceAll('#', '');
    final hexMatch = RegExp(r'([A-Fa-f0-9]{8}|[A-Fa-f0-9]{6}|[A-Fa-f0-9]{3})').firstMatch(str);
    if (hexMatch != null) {
      var hex = hexMatch.group(1)!;
      if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
      if (hex.length == 6) hex = 'FF$hex';
      if (hex.length == 8) {
        try { return Color(int.parse(hex, radix: 16)); } catch (_) {}
      }
    }
    return null;
  }

  Future<void> _loadSvgPaths() async {
    final svgString = await rootBundle.loadString(assetSvg);
    final doc = xml.XmlDocument.parse(svgString);

    cssClassStyles.clear();
    for (final styleNode in doc.findAllElements('style')) {
      _parseStyleBlock(styleNode.text);
    }

    final nodes = doc.findAllElements('path').toList();
    final List<SvgPathData> parsed = [];

    for (final node in nodes) {
      final d = node.getAttribute('d');
      if (d == null || d.trim().isEmpty) continue;

      String? stroke = node.getAttribute('stroke') ?? _parseStyle(node.getAttribute('style'))['stroke'] ?? _getInheritedAttribute(node, 'stroke');
      String? fill = node.getAttribute('fill') ?? _parseStyle(node.getAttribute('style'))['fill'] ?? _getInheritedAttribute(node, 'fill');
      String? strokeWidthStr = node.getAttribute('stroke-width') ?? _parseStyle(node.getAttribute('style'))['stroke-width'] ?? _getInheritedAttribute(node, 'stroke-width');

      final classAttr = node.getAttribute('class');
      if (classAttr != null) {
        for (final cls in classAttr.split(RegExp(r'\s+'))) {
          final map = cssClassStyles[cls];
          if (map != null) {
            fill ??= map['fill'];
            stroke ??= map['stroke'];
            strokeWidthStr ??= map['stroke-width'];
          }
        }
      }
      
      double strokeWidth = 1.0;
      if (strokeWidthStr != null) {
        final cleaned = strokeWidthStr.replaceAll(RegExp(r'px|pt|em'), '').trim();
        strokeWidth = double.tryParse(cleaned) ?? (int.tryParse(cleaned)?.toDouble() ?? 1.0);
      }

      final parsedFillColor = _parseColor(fill);
      final parsedStrokeColor = _parseColor(stroke);
      final finalStrokeColor = parsedStrokeColor ?? parsedFillColor ?? Colors.black;

      try {
        final path = parseSvgPathData(d);
        double len = 0.0;
        for (final m in path.computeMetrics()) {
          len += m.length;
        }
        final isClosed = d.contains(RegExp(r'[zZ]'));
        parsed.add(SvgPathData(
          path: path,
          length: len,
          strokeColor: finalStrokeColor,
          strokeWidth: strokeWidth,
          fillColor: parsedFillColor,
          closed: isClosed,
        ));
      } catch (e) {
        debugPrint('SVG path data parsing failed for an element: $e');
      }
    }

    if (parsed.isNotEmpty) {
      Rect global = parsed.first.path.getBounds();
      for (final p in parsed.skip(1)) {
        global = global.expandToInclude(p.path.getBounds());
      }
      
      const eps = 1e-6;
      final List<SvgPathData> finalList = [];
      for (final p in parsed) {
        final b = p.path.getBounds();
        final areaRatio = (b.width * b.height) / ((global.width * global.height) + eps);
        final isHuge = areaRatio > 0.92;
        if (isHuge) {
          finalList.add(p.copyWith(hidden: true));
        } else {
          finalList.add(p);
        }
      }
      svgPaths = finalList;
    } else {
      svgPaths = parsed;
    }
  }
 

  void _restart() {
    _controller.reset();
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7), 
      body: Stack( 
        children: [
          
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter, 
              child: Padding(
                padding: const EdgeInsets.only(top: 20.0), 
                child: Column(
                  mainAxisSize: MainAxisSize.max, 
                  children: [
                    
                    SizedBox(
                      width: double.infinity,
                      height: MediaQuery.of(context).size.height * 0.5, 
                      child: ready
                          ? svgPaths.isEmpty
                              ? const Center(
                                  child: Text(
                                    "Error: No paths found or failed to load SVG.",
                                    style: TextStyle(color: Colors.red, fontSize: 16),
                                  ),
                                )
                              : AnimatedBuilder(
                                  animation: _controller,
                                  builder: (context, _) {
                                    return CustomPaint(
                                      size: Size.infinite,
                                      painter: StrokeFillPainter(
                                        svgPaths: svgPaths,
                                        progress: _controller.value,
                                        totalLength: totalLength,
                                      ),
                                    );
                                  },
                                )
                          : const Center(child: CircularProgressIndicator(color: Colors.blue)),
                    ),
            
                    const SizedBox(height: 32),
            
                    // 2. TEXT ANIMATION (SYNCED)
                    AnimatedCursiveText(
                      controller: _controller,
                      text: '𝑀𝓊𝒷𝒶𝓇𝒶𝓀 𝒬𝒶𝓏𝒾',
                      style: const TextStyle(
                        fontSize: 36,
                        color: ui.Color.fromARGB(255, 7, 7, 7), // Blue text
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          
         
          Positioned(
            top: 40, 
            right: 10,
            child: TextButton.icon(
              onPressed: _restart,
              icon: const Icon(Icons.refresh, color: ui.Color.fromARGB(255, 255, 255, 255)),
              label: const Text(
                '',
                style: TextStyle(color: Colors.blue, fontWeight: FontWeight.bold),
              ),
              style: TextButton.styleFrom(
                backgroundColor: Colors.transparent, 
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AnimatedCursiveText extends StatelessWidget {
  final AnimationController controller;
  final String text;
  final TextStyle style;

  const AnimatedCursiveText({
    super.key,
    required this.controller,
    required this.text,
    required this.style,
  });

  @override
  Widget build(BuildContext context) {
    
    final List<String> characters = text.characters.toList();
    final int totalCharacters = characters.length;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        
        final double progress = controller.value;
        final int visibleCharactersCount = (totalCharacters * progress).ceil();
        
        
        final String displayedText = characters.take(visibleCharactersCount).join();

        return Text(
          displayedText,
          style: style,
        );
      },
    );
  }
}


class StrokeFillPainter extends CustomPainter {
  final List<SvgPathData> svgPaths;
  final double progress;
  final double totalLength;

  StrokeFillPainter({
    required this.svgPaths,
    required this.progress,
    required this.totalLength,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (svgPaths.isEmpty) return;

   
    Rect bounds = Rect.zero;
    bool first = true;
    for (final p in svgPaths) {
      final b = p.path.getBounds();
      if (first) {
        bounds = b;
        first = false;
      } else {
        bounds = bounds.expandToInclude(b);
      }
    }
    if (bounds.width == 0 || bounds.height == 0) return;

    
    final scale = 0.9 * (size.width / bounds.width).clamp(0.0, (size.height / bounds.height));
    final dx = (size.width - bounds.width * scale) / 2 - bounds.left * scale;
    final dy = (size.height - bounds.height * scale) / 2 - bounds.top * scale;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    
    final drawLimit = totalLength * progress;
    double consumed = 0.0;

    for (final sp in svgPaths) {
      if (sp.hidden) continue; 

      final pathStart = consumed;
      final pathEnd = consumed + sp.length;
      
      
      double pathProgress;
      if (drawLimit <= pathStart) {
        pathProgress = 0.0;
      } else if (drawLimit >= pathEnd) {
        pathProgress = 1.0;
      } else {
        pathProgress = (drawLimit - pathStart) / sp.length;
      }

      
      if (sp.fillColor != null && sp.closed) {
        final fillPaint = Paint()
          ..style = PaintingStyle.fill
          ..color = sp.fillColor!.withOpacity(pathProgress.clamp(0.0, 1.0));
        canvas.drawPath(sp.path, fillPaint);
      }

      
      final strokePaint = Paint()
        ..style = PaintingStyle.stroke
        ..color = sp.strokeColor
        ..strokeWidth = sp.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      if (pathProgress >= 1.0) {
        canvas.drawPath(sp.path, strokePaint);
      } else if (pathProgress > 0.0) {
        final pathMetrics = sp.path.computeMetrics();
        final totalLength = pathMetrics.fold(0.0, (sum, m) => sum + m.length);
        double lengthToDraw = totalLength * pathProgress;

        final partial = Path();
        for (final metric in pathMetrics) {
          if (lengthToDraw <= 0) break;
          final segmentLength = metric.length;
          final start = 0.0;
          final end = (lengthToDraw).clamp(0.0, segmentLength);
          
          partial.addPath(metric.extractPath(start, end), Offset.zero);
          lengthToDraw -= segmentLength;
        }
        canvas.drawPath(partial, strokePaint);
      }

      consumed += sp.length;
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant StrokeFillPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.svgPaths.length != svgPaths.length;
  }
}