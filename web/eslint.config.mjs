import js from '@eslint/js';
import globals from 'globals';

// Airbnb-derived rules for classic browser scripts, without a Babel/React/bundler dependency.
// The legacy airbnb-base preset does not declare compatibility with this ESLint major.
export default [
  {
    files: ['public/*.js', 'scripts/head.js'],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: 'script',
      globals: globals.browser,
    },
    rules: {
      ...js.configs.recommended.rules,
      'no-var': 'error',
      'prefer-const': 'error',
      'prefer-arrow-callback': 'error',
      'object-shorthand': 'error',
      'prefer-template': 'error',
      'no-useless-concat': 'error',
      'no-new-wrappers': 'error',
      'no-eval': 'error',
      'no-implied-eval': 'error',
      'no-alert': 'error',
      'no-shadow': 'error',
      'no-underscore-dangle': 'error',
      'no-param-reassign': ['error', { props: false }],
      'no-plusplus': ['error', { allowForLoopAfterthoughts: true }],
      'no-use-before-define': ['error', { functions: false }],
      'one-var': ['error', 'never'],
      'array-callback-return': 'error',
      'consistent-return': 'error',
      'default-case': 'error',
      'dot-notation': 'error',
      eqeqeq: ['error', 'always'],
      curly: ['error', 'all'],
    },
  },
];
