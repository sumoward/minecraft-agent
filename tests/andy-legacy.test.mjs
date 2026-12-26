import assert from 'node:assert/strict';
import { test } from 'node:test';
import { parseAndyLegacyCommand } from '../vendor/mindcraft/src/agent/commands/index.js';
import { useVersion } from '../vendor/mindcraft/src/utils/mcdata.js';

useVersion('1.21.6');
const backticks = '\x60'.repeat(3);

test('Andy does not execute legacy examples in fenced code', () => {
    assert.equal(parseAndyLegacyCommand('Example:\n' + backticks + 'text\n!placeHere("gold_block")\n' + backticks), null);
    assert.equal(parseAndyLegacyCommand('~~~text\n!moveAway(8)\n~~~'), null);
    assert.equal(parseAndyLegacyCommand(backticks + '\n!moveAway(8)'), null);
});

test('Andy can execute an allowed legacy command outside a fence', () => {
    const message = backticks + '\n!placeHere("gold_block")\n' + backticks + '\nChecking now. !stats';
    const command = parseAndyLegacyCommand(message);
    assert.equal(command.commandName, '!stats');
    assert.equal(message.slice(command.start, command.end), '!stats');
    assert.equal(parseAndyLegacyCommand(''), null);
    assert.equal(parseAndyLegacyCommand('!newAction("no")'), null);
});
