const test = require('node:test');
const assert = require('node:assert/strict');

const { compile } = require('../compile');

test('generated character classes use peg$advance and helper references without embedding definitions', () => {
  const result = compile(`Main
  = [a-z] [0-9] [a-z]`, { target: 'browser' });

  assert.equal(result.success, true);
  assert.equal((result.code.match(/function peg\$class\$/g) ?? []).length, 3);
  for (const helperName of [
    'peg$advance',
    'peg$success',
    'peg$failure',
    'peg$matchText',
    'peg$matchAny',
    'peg$mark',
    'parseFullSource',
  ]) {
    assert.equal(
      (result.code.match(new RegExp(`function ${helperName.replaceAll('$', '\\$')}`, 'g')) ?? []).length,
      1,
      `${helperName} should be emitted once`,
    );
  }
  assert.equal((result.code.match(/return peg\$success\(peg\$advance\(\)\)/g) ?? []).length, 3);

  const execute = new Function(`${result.code}\nreturn parse;`);
  const parse = execute();
  assert.equal(parse('a1z').success, true);
  assert.equal(parse('A1z').success, false);
});
