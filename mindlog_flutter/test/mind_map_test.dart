import 'package:flutter_test/flutter_test.dart';
import 'package:mindlog_flutter/main.dart';

void main() {
  test('seed data generates a connected mind map', () {
    final data = MindLogData.seed();
    final layout = MindMapLayout.build(data.workspaces.first, data.modules);

    expect(data.workspaces.first.name, '机器学习学习日志');
    expect(data.modules, hasLength(4));
    expect(layout.nodes.length, greaterThan(4));
    expect(layout.links.length, greaterThan(3));
  });
}
