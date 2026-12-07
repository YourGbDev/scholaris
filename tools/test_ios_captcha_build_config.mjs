import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';

// AGENTS.md: CAPTCHA is mandatory for every Scholaris IPA. The workflow must
// hard-code the enabled flag so no trigger or input can produce a CAPTCHA-off build.
const workflow = await readFile(new URL('../.github/workflows/build_ios.yml', import.meta.url), 'utf8');

const flags = [...workflow.matchAll(/SCHOLARIS_CAPTCHA_ENABLED=(\S+)/g)].map((m) => m[1]);
assert.ok(flags.length > 0, 'The iOS build must set its CAPTCHA flag');
for (const flag of flags) {
  assert.equal(flag, 'true', `SCHOLARIS_CAPTCHA_ENABLED must be the literal true, found: ${flag}`);
}
assert.doesNotMatch(workflow, /SCHOLARIS_CAPTCHA_ENABLED=\$\{\{/, 'The CAPTCHA flag must not depend on an expression or input');
assert.match(workflow, /--dart-define=SCHOLARIS_CAPTCHA_SITE_KEY=\S+/, 'The build must pass the configured CAPTCHA site key');
assert.match(
  workflow,
  /--dart-define=SCHOLARIS_CAPTCHA_PAGE_URL=https:\/\/scholaris-captcha\.pages\.dev\/captcha_challenge/,
  'The build must pass the CAPTCHA challenge page',
);

// A manual run that asks for CAPTCHA off must fail before building anything.
const guard = workflow.match(/- name: Require CAPTCHA[^\n]*\n\s*if: \$\{\{\s*(.*?)\s*\}\}/)?.[1];
assert.ok(guard, 'The workflow must fail manual runs that request CAPTCHA off');
const steps = workflow.indexOf('steps:');
assert.ok(workflow.indexOf('- name: Require CAPTCHA') > steps
  && workflow.indexOf('- name: Require CAPTCHA') < workflow.indexOf('flutter build ios'),
  'The CAPTCHA guard must run before the build');
for (const [eventName, input, fails] of [
  ['push', undefined, false],
  ['workflow_dispatch', true, false],
  ['workflow_dispatch', 'true', false],
  ['workflow_dispatch', false, true],
  ['workflow_dispatch', 'false', true],
]) {
  const actual = vm.runInNewContext(guard, {
    github: {event_name: eventName},
    inputs: {captcha_enabled: input},
  });
  assert.equal(actual, fails, `Unexpected guard result for ${eventName}/${input}`);
}
console.log('PASS: every iOS build hard-codes CAPTCHA on; manual runs requesting CAPTCHA off fail before building');
