Main
  = LeadingWhitespace @Program _

Program
  = fileInitializer:(@FileInitializer EndOfStatement _)?
    initializer:(@Initializer EndOfStatement _)? 
    rules:Rule|.., _| {
      let result = {}
      if (fileInitializer) result.fileInitializer = fileInitializer;
      if (initializer) result.initializer = initializer;
      result.rules = rules;
      return result;
    }
  
FileInitializer
  = '{{' body:InsideBalancedBraces '}}' {
      return body;
    }

Initializer
  = '{' body:InsideBalancedBraces '}' {
      return body;
    }

Rule
  = ruleInfo:RuleHeader body:Expression EndOfStatement {
    const { name, parameters } = ruleInfo;
    return {
      name,
      templateParameters: parameters?.templateParameters ?? [],
      valueParameters: parameters?.valueParameters ?? [],
      body,
    }
  }

RuleHeader
  = name:Identifier parameters:RuleParameters __ Equals __ {
    return {
      name,
      parameters,
    };
  }

Equals
  = !'=>' '='

RuleParameters
  = templateParameters:RuleTemplateParameters? valueParameters:RuleValueParameters {
      return {
        templateParameters: templateParameters ?? [],
        valueParameters: valueParameters,
      };
    }
  / Empty {
    return {
      templateParameters: [],
      valueParameters: {
        parameters: [],
        restParameter: null,
      },
    }
  }

RuleTemplateParameters
  = '<' _ @RuleTemplateParameter|1.., _ ',' _| _ '>'

RuleTemplateParameter
  = name:Identifier defaultValue:(_ '=' _ @Expression)? {
      return {
        name,
        defaultValue,
      };
  }

RuleValueParameters
  = '(' _ @RuleValueParameterList _ ')'

RuleValueParameterList
  = parameters:RuleValueParameter|1.., _ ',' _| restParameter:(_ ',' @(_ @RuleRestValueParameter)?)? {
    return {
      parameters,
      restParameter,
    };
  }
  / restParameter:RuleRestValueParameter {
    return {
      parameters: [],
      restParameter,
    };
  }
  / Empty {
    return {
      parameters: [],
      restParameter: null,
    }
  }

RuleValueParameter
  = name:Identifier defaultValue:(_ '=' _ @JavascriptExpression)? {
      return {
        type: 'normal',
        name,
        defaultValue,
      };
  }

RuleRestValueParameter
  = '...' name:Identifier {
      return {
        type: 'rest',
        name,
      };
  }

EndOfStatement
  = (_ ';')+
  / InLineWhitespace EndOfLine
  / _ EndOfFile

Expression
  = ChoiceExpression

ChoiceExpression
  = choices:ActionExpression|1.., __ '/' __| {
    if (choices.length === 1) {
      return choices[0];
    } else {
      return {
        type: 'choice',
        choices,
      };
    }
  }

ActionExpression
  = FOR __ modifier:(@ForModifier __)? '(' _ loopVariable:Identifier ':' iterable:JavascriptExpressionInsideParentheses ')' __ expression:ActionExpression {
    let isAny = modifier?.type === 'any';
    let separator = modifier?.type === 'separated' ? modifier.separator : null;

    return {
      type: 'iterated',
      generationType: isAny ? 'choice' : 'sequence',
      separator,
      iterableExpression: iterable,
      loopVariable: { name: loopVariable },
      expression,
    };
  }
  / expression:(BareComputedValue / PrefixedExpression) __ '??' __ defaultValue:JavascriptExpression {
    return {
      type: 'defaultValue',
      expression,
      defaultValue,
    }
  }
  / SequenceExpression

ForModifier
  = FOR_ANY { return { type: 'any' }; }
  / '<' _ separator:Expression _ '>' { return { type: 'separated', separator }; }

ActionBlock
  = '{' body:InsideBalancedBraces '}' {
    return { body };
  }

SequenceExpression
  = items:SequenceElement|1.., __| returnExpression:(__ '=>' __ @JavascriptExpression)? {
    return {
      type: 'sequence',
      items,
      returnExpression,
    }
  }

SequenceElement
  = ComputedValue
  / labels:Labels expression:PrefixedExpression {
      return {
        ...labels,
        expression,
      };
    }

BareComputedValue
  = '=' expression:JavascriptExpression {
    return {
      type: 'value',
      expression,
    };
  }

ComputedValue
  = labels:ComputedValueLabels expression:JavascriptExpression {
    return {
      ...labels,
      expression: {
        type: 'value',
        expression,
      },
    }
  }

ComputedValueLabels
  = localName:(@Identifier '=')? pick:ComputedValuePick {
    return {
      localName: localName !== null ? { name: localName } : null,
      ...pick,
    }
  }
  / localName:Identifier '=' {
    return {
      localName: { name: localName },
      isSpread: false,
      pluckType: 'none',
    }
  }
  / '=' {
    return {
      localName: null,
      isSpread: false,
      pluckType: 'none',
    }
  }

ComputedValuePick
  = '@' name:NamedPluckName? '=' {
    return {
      isSpread: false,
      pluckType: name ? 'named' : 'standard',
      pluckName: name ?? null,
    }
  }
  / spreadTypeSigil:('@:' / '@')? '...' '=' {
    return {
      isSpread: true,
      pluckType: spreadTypeSigil === '@:' ? 'named' : spreadTypeSigil === '@' ? 'standard' : 'none',
      pluckName: null,
    };
  }

Labels
  = localName:LocalName? pick:Pick? {
    pick ??= { isSpread: false, pluckType: 'none' };
    let result = {
      localName: localName ?? null,
      ...pick,
    }
    return result;
  }

LocalName
  = name:Identifier ':' {
    return { name }
  }

Pick
  = Spread
  / Pluck

Spread
  = spreadTypeSigil:('@:' / '@')? '...' {
    return {
      isSpread: true,
      pluckType: spreadTypeSigil === '@:' ? 'named' : spreadTypeSigil === '@' ? 'standard' : 'none',
    }
  }

Pluck
  = '@' name:NamedPluckName ':' {
    return {
      isSpread: false,
      pluckType: 'named',
      pluckName: name,
    }
  }
  / '@' {
    return {
      isSpread: false,
      pluckType: 'standard',
      pluckName: null,
    }
  }

NamedPluckName
  = name:Identifier { return { type: 'identifier', name }; }
  / name:String { return { type: 'literal', name }; }
  / '[' _ expression:JavascriptExpression _ ']' { return { type: 'computed', expression }; }

PrefixedExpression
  = prefixInfo:Prefix? base:SuffixedExpression {
    if (!prefixInfo) {
      return base;
    } else {
      return {
        ...prefixInfo,
        expression: base,
      };
    }
  }

Prefix
  = '&' !'{' { return { type: 'lookahead', lookaheadType: 'positive' }; }
  / '!' !'{' { return { type: 'lookahead', lookaheadType: 'negative' }; }
  / '$' { return { type: 'text' }; }

SuffixedExpression
  = base:PrimaryExpression suffix:Suffix? {
    if (!suffix) {
      return base;
    } else {
      return {
        type: suffix.type,
        expression: base,
        ...suffix.data,
      };
    }
  }

Suffix
  = data:Optional { return { type: 'optional', data }; }
  / repeated:RepeatedExpression? quantifier:Quantifier {
    return {
      type: 'repeated',
      data: {
        separator: repeated?.separator ?? null,
        quantifier: {
          type: quantifier.type,
          ...quantifier.data,
        }
      }
    }
  }

Optional
  = '?' {
    return {}
  }

Quantifier
  = '*' { return { type: 'zeroOrMore' } }
  / '+' { return { type: 'oneOrMore' } }
  / '{' _ min:JavascriptExpression? _ '..' _ max:JavascriptExpression? _ '}' {
    return { type: 'range', data: { min, max } };
  }
  / '{' _ count:JavascriptExpression _ '}' {
    return { type: 'count', data: { count } };
  }

RepeatedExpression
  = '<' _ separator:Expression _ '>' {
    return  { separator }
  }

PrimaryExpression
  = info:RuleReference { return { type: 'ruleReference', ...info }; }
  / info:Literal { return { type: 'literal', ...info }; }
  / info:Class { return { type: 'class', ...info }; }
  / '(' _ expression:Expression _ ')' { return { type: 'group', expression }; }
  / info:Guard { return { type: 'guard', ...info }; }
  / info:MatchText { return { type: 'matchText', ...info }; }
  / ANY { return { type: 'any' }; }
  / EMPTY { return { type: 'empty' }; }
  / FAIL { return { type: 'fail' }; }
  / EOI { return { type: 'eoi' }; }

RuleReference
  = !RuleHeader name:Identifier args:RuleArguments? {
    return {
      type: 'ruleReference',
      name,
      templateArguments: args?.templateArguments,
      valueArguments: args?.valueArguments,
    }
  }

RuleArguments
  = templateArguments:RuleTemplateArguments? valueArguments:RuleValueArguments {
      return {
        templateArguments,
        valueArguments,
      };
    }

RuleTemplateArguments
  = '<' _ @RuleTemplateArgument|1.., _ ',' _| _ '>'

RuleTemplateArgument
  = Expression

RuleValueArguments
  = '(' _ @RuleValueArgumentList _ ')'

RuleValueArgumentList
  = @RuleValueArgument|1.., _ ',' _| (_ ',')? 
  / Empty {
    return [];
  }

RuleValueArgument
  = isSpread:'...'? expression:JavascriptExpression {
    return { isSpread: isSpread != null, expression };
  }

Literal
  = value:String options:StringMatchOptions { return { value, ...options }; }

StringMatchOptions
  = isCaseInsensitive:'i'? {
    return {
      isCaseInsensitive: isCaseInsensitive != null,
    }
  }

Class
  = '[' inverted:'^'? hasDashElement:'-'? elements:ClassElement* ']' options:StringMatchOptions {
    return {
      type: 'class',
      inverted: inverted != null,
      elements: hasDashElement ? [{ type: 'character', character: '-' }, ...elements] : elements,
      ...options,
    };
  }

ClassElement
  = info:ClassRange { return { type: 'range', ...info}}
  / info:ClassCharacter { return { type: 'character', ...info }; }

ClassRange
  = start:ClassCharacter '-' end:ClassCharacter {
    return {
      start,
      end,
    };
  }

ClassCharacter
  = !']' !'\\' !'-' character:. { return { character }; }
  / '\\' @ClassEscapeSequence

ClassEscapeSequence
  = ']' { return { character: ']' }; }
  / '-' { return { character: '-' }; }
  / character:EscapeSequence { return { character }; }

Guard
  = REQUIRE _ action:JavascriptExpression {
    return { action };
  }

MatchText
  = '*' expression:JavascriptExpression options:('#' @StringMatchOptions)? { return { expression, ...options }; }
  / '`' &('(' / '{') expression:JavascriptExpression '`' options:(@StringMatchOptions)? { return { expression, ...options }; }

JavascriptExpression
  = name:Identifier { return { type: 'identifier', name }; }
  / value:Integer { return { type: 'literal', value }; }
  / value:String { return { type: 'literal', value }; }
  / '(' expression:InsideBalancedParentheses ')' { return { type: 'expression', expression }; }
  / block:ActionBlock { return { type: 'block', body: block.body }; }

JavascriptExpressionInsideParentheses
  = _ name:Identifier _ &")" { return { type: 'identifier', name }; }
  / _ value:Integer _ &")" { return { type: 'literal', value }; }
  / _ value:String _ &")" { return { type: 'literal', value }; }
  / _ block:ActionBlock _ &")" { return { type: 'block', body: block.body }; }
  / expression:InsideBalancedParentheses &")" { return { type: 'expression', expression }; }

BalancedParentheses
  = '(' InsideBalancedParentheses ')'

InsideBalancedParentheses
  = $(BalancedParenthesesElement*)

BalancedParenthesesElement
  = ![()] .
  / BalancedParentheses

BalancedBraces
  = $('{' InsideBalancedBraces '}')

InsideBalancedBraces
  = $(BalancedBracesElement*)

BalancedBracesElement
  = ![{}] .
  / BalancedBraces

Integer
  = digits:$[0-9]+ { return parseInt(digits, 10) }

Identifier
  = name:$(IdStart IdContinue*) _Z { return name; }

IdStart
  = [a-zA-Z_]

IdContinue
  = [a-zA-Z0-9_]

_Z
  = !IdContinue

String
  = '"' characters:DoubleStringCharacter* '"' {
    return characters.join('');
  }
  / "'" characters:SingleStringCharacter* "'" {
    return characters.join('');
  }

DoubleStringCharacter
  = !'"' !'\\' character:. { return character; }
  / '\\' @EscapeSequence

SingleStringCharacter
  = !"'" !'\\' character:. { return character; }
  / '\\' @EscapeSequence

EscapeSequence
  = 'b' { return '\b'; }
  / 'f' { return '\f'; }
  / 'n' { return '\n'; }
  / 'r' { return '\r'; }
  / 't' { return '\t'; }
  / 'v' { return '\v'; }
  / character:['"\\] { return character; }
  / 'u' charCode:$(HexDigit HexDigit HexDigit HexDigit) { return String.fromCharCode(parseInt(charCode, 16)); }

HexDigit
  = [0-9a-fA-F]

Whitespace
  = [ \t\r\n]

FOR
  = '?for' _Z

FOR_ANY
  = 'any' _Z

REQUIRE
  = '?require' _Z

ANY
  = '?any' _Z

EMPTY
  = '?empty' _Z

FAIL
  = '?fail' _Z

EOI
  = '?eoi' _Z

_
  = __?

__
  = Whitespace+ (Comment (Whitespace+ / EndOfFile))*

Comment
  = LineComment { return null }
  / BlockComment { return null }

LineComment
  = '//' (!EndOfLine .)*

BlockComment
  = '/*' (!'*/' !'/*' . / BlockComment)*'*/'

InLineWhitespace
  = ([ \t]+ (Comment ([ \t]+ / &EndOfLine / EndOfFile))*)?

LeadingWhitespace
  = Comment __ / _

EndOfLine
  = '\r\n'
  / '\n'
  / '\r'

EndOfFile
  = !.

Empty
  = ''