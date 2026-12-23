// The invite page's logic (tech spec 9.4). Run: node --test site/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { codeFrom } from './invite.js';

const site = 'https://tend-6035a.web.app';

test('the code comes from /i/<code>, as the app shares it', () => {
  assert.equal(codeFrom(`${site}/i/3f2a9c1b7d4e`), '3f2a9c1b7d4e');
  assert.equal(codeFrom(`${site}/i/3f2a9c1b7d4e/`), '3f2a9c1b7d4e');
});

test('or from ?invite=, which the app also reads', () => {
  assert.equal(codeFrom(`${site}/?invite=3f2a9c1b7d4e`), '3f2a9c1b7d4e');
});

test('no code, or a bad one, shows the page without a code', () => {
  assert.equal(codeFrom(`${site}/`), null);
  assert.equal(codeFrom(`${site}/i/abc`), null);
  assert.equal(codeFrom(`${site}/i/<script>`), null);
  assert.equal(codeFrom(`${site}/x/3f2a9c1b7d4e`), null);
});
