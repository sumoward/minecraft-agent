import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const repo = fileURLToPath(new URL('../', import.meta.url));

test('install replaces the inline Andy patch and can reapply the current patch', () => {
    const fixture = mkdtempSync(join(tmpdir(), 'minecraft-agent-installer-'));
    try {
        for (const file of ['scripts', 'config/agent.env.example']) {
            cpSync(join(repo, file), join(fixture, file), { recursive: true });
        }
        const vendor = join(fixture, 'vendor/mindcraft');
        const git = (...args) => execFileSync('git', ['-C', vendor, ...args], { encoding: 'utf8' });
        mkdirSync(join(fixture, 'vendor'));
        execFileSync('git', ['clone', '--quiet', '--shared', join(repo, 'vendor/mindcraft'), vendor]);
        const agent = join(vendor, 'src/agent/agent.js');
        const upstream = readFileSync(agent, 'utf8');
        const inline = upstream.replace('const command = parseCommandBlock(res);',
            "let command = parseCommandBlock(res);\n            if (!command) command = parseLegacyCommand(res);");
        assert.notEqual(inline, upstream);
        writeFileSync(agent, inline);
        const settings = join(vendor, 'settings.js');
        const localSettings = readFileSync(settings, 'utf8') + '\n// local settings edit\n';
        writeFileSync(settings, localSettings);
        const localFile = join(vendor, 'profiles/local-test.json');
        writeFileSync(localFile, '{}\n');

        const bin = join(fixture, 'bin');
        const calls = join(fixture, 'calls');
        mkdirSync(bin);
        writeFileSync(join(bin, 'curl'), '#!/usr/bin/env bash\nexit 0\n', { mode: 0o755 });
        for (const tool of ['npm', 'ollama']) {
            writeFileSync(join(bin, tool), '#!/usr/bin/env bash\nprintf "%s %s\\n" "${0##*/}" "$*" >> "$CALLS"\n', { mode: 0o755 });
        }
        const run = () => execFileSync('bash', ['scripts/install.sh'], {
            cwd: fixture,
            env: { HOME: fixture, PATH: bin + ':' + process.env.PATH, CALLS: calls },
        });

        for (let attempt = 0; attempt < 2; attempt++) {
            run();
            git('apply', '--reverse', '--check', join(fixture, 'scripts/andy-legacy.patch'));
            assert.equal(readFileSync(localFile, 'utf8'), '{}\n');
            assert.equal(readFileSync(settings, 'utf8'), localSettings);
        }
        const expectedCalls = [
            'npm pkg set dependencies.mineflayer=4.39.0',
            'npm install --include=dev',
            'ollama pull sweaterdog/andy-4:micro-q8_0',
            'ollama pull embeddinggemma',
        ];
        assert.deepEqual(readFileSync(calls, 'utf8').trim().split('\n'), [...expectedCalls, ...expectedCalls]);
    } finally {
        rmSync(fixture, { recursive: true, force: true });
    }
});
