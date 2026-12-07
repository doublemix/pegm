const test = require('node:test');
const assert = require('node:assert/strict');

const { compile } = require('../compile');

test('generated character classes use peg$advance and helper references without embedding definitions', () => {
  const result = compile(`Main
  = [a-z] [0-9] [a-z]`, { target: 'browser' });

  assert.equal(result.success, true);
  const classHelpers = result.code.match(/function peg\$class\$\d+\(\) \{[\s\S]*?\n  \}/g) ?? [];
  assert.equal(classHelpers.length, 3);
  for (const helper of classHelpers) {
    assert.match(helper, /return peg\$success\(peg\$advance\(\)\)/);
  }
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
  const execute = new Function(`${result.code}\nreturn parse;`);
  const parse = execute();
  assert.equal(parse('a1z').success, true);
  assert.equal(parse('A1z').success, false);
});

test('template arguments preserve enclosing sequence locals', () => {
  const result = compile(`Main
  = MainCore(0)

MainCore(parameter)
  = localName:Expression
    Templated<Parameterized(parameter)>()

Templated<T>()
  = T

Parameterized(parameter)
  = ?empty

Expression
  = ?empty`, { target: 'browser' });

  assert.equal(result.success, true);
  const parse = new Function(`${result.code}\nreturn parse;`)();
  assert.deepEqual(parse(''), { success: true, value: [null, null] });
});

test('spread arguments feed fixed and rest parameters in order', () => {
  const result = compile(`{{ const values = [undefined, 2, 3]; }}
Main
  = Capture(...values, 4)

Capture(value = 9, ...rest)
  = @=({ value, rest })`, { target: 'browser' });

  assert.equal(result.success, true);
  const parse = new Function(`${result.code}\nreturn parse;`)();
  assert.deepEqual(parse(''), {
    success: true,
    value: { value: 9, rest: [2, 3, 4] },
  });
});

test('rest parameters collect an empty argument list', () => {
  const result = compile(`Main
  = Capture()

Capture(...rest)
  = @=rest`, { target: 'browser' });

  assert.equal(result.success, true);
  const parse = new Function(`${result.code}\nreturn parse;`)();
  assert.deepEqual(parse(''), { success: true, value: [] });
});
