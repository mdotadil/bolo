import 'package:flutter_test/flutter_test.dart';
import 'package:bolo/features/core_board/fill_ai.dart';
import 'package:bolo/services/edge_ai_fill_model.dart';

void main() {
  test('the examples go into the system instruction, words end in an arrow',
      () {
    final prompt = fillPrompt('en');
    final messages = aiFillMessages(prompt.system, prompt.shots, 'I want go');
    expect(
      messages.system,
      '${prompt.system}\n'
      '\n'
      'I want drink juice -> I want to drink juice.\n'
      'you happy -> You are happy.\n'
      'where ball -> Where is the ball?',
    );
    expect(messages.user, 'I want go ->');
  });

  // No binding and no plugin here: a native call would throw.
  test('constructing touches nothing', () {
    expect(EdgeAiFillModel.new, returnsNormally);
  });
}
