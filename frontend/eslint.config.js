import js from '@eslint/js'
import globals from 'globals'
import reactHooks from 'eslint-plugin-react-hooks'
import reactRefresh from 'eslint-plugin-react-refresh'
import tseslint from 'typescript-eslint'

const restrictStandaloneArrows = {
  selector: 'VariableDeclarator > ArrowFunctionExpression.init',
  message: 'Use a named function declaration for a standalone function.',
}

const restrictForEach = {
  selector:
    'CallExpression[callee.type="MemberExpression"][callee.computed=false][callee.property.name="forEach"], ' +
    'CallExpression[callee.type="MemberExpression"][callee.property.value="forEach"]',
  message: 'Use a for...of loop for iteration with side effects.',
}

export default tseslint.config(
  { ignores: ['dist', 'playwright-report', 'test-results'] },
  {
    extends: [js.configs.recommended, ...tseslint.configs.recommended],
    files: ['**/*.{ts,tsx}'],
    languageOptions: {
      ecmaVersion: 2022,
      globals: globals.browser,
    },
    plugins: {
      'react-hooks': reactHooks,
      'react-refresh': reactRefresh,
    },
    rules: {
      ...reactHooks.configs.recommended.rules,
      'react-refresh/only-export-components': ['warn', { allowConstantExport: true }],
      'max-len': [
        'error',
        {
          code: 120,
          ignoreUrls: true,
          ignoreStrings: true,
          ignoreTemplateLiterals: true,
          ignoreRegExpLiterals: true,
        },
      ],
      'no-restricted-syntax': ['error', restrictStandaloneArrows, restrictForEach],
    },
  },
  {
    files: ['src/**/*.{ts,tsx}'],
    ignores: ['**/*.test.{ts,tsx}'],
    rules: {
      'no-restricted-syntax': [
        'error',
        restrictStandaloneArrows,
        restrictForEach,
        {
          selector:
            'ArrowFunctionExpression[body.body.length>1], ' +
            ':matches(CallExpression > FunctionExpression.arguments, ' +
            'JSXExpressionContainer > FunctionExpression, ' +
            'Property[method=false] > FunctionExpression.value)' +
            '[id=null][body.body.length>1]',
          message: 'Name callbacks that contain more than one statement.',
        },
      ],
    },
  },
)
