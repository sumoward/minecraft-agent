import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const repo = fileURLToPath(new URL('../', import.meta.url));
const survivalProfile = 'vendor/mindcraft/profiles/defaults/survival.json';

test('only the survival scout goal switches from automatic combat to retreat', () => {
    const fixture = mkdtempSync(join(tmpdir(), 'minecraft-agent-launcher-'));
    try {
        for (const file of ['scripts', 'config/goals.json']) {
            cpSync(join(repo, file), join(fixture, file), { recursive: true });
        }
        mkdirSync(join(fixture, dirname(survivalProfile)), { recursive: true });
        copyFileSync(join(repo, survivalProfile), join(fixture, survivalProfile));
        mkdirSync(join(fixture, 'vendor/mindcraft/node_modules'));
        writeFileSync(join(fixture, 'vendor/mindcraft/main.js'), '');
        mkdirSync(join(fixture, 'bin'));
        writeFileSync(join(fixture, 'bin/curl'), '#!/usr/bin/env bash\nexit 0\n', { mode: 0o755 });
        const env = {
            PATH: join(fixture, 'bin') + ':' + process.env.PATH,
            HOME: fixture,
        };
        const run = (...args) => {
            const result = spawnSync('bash', ['scripts/run.sh', ...args], { cwd: fixture, env, encoding: 'utf8' });
            assert.equal(result.status, 0, result.stderr);
            return JSON.parse(readFileSync(join(fixture, 'vendor/mindcraft/profiles/brian_bot.json'), 'utf8'));
        };
        const survival = JSON.parse(readFileSync(join(repo, survivalProfile), 'utf8'));
        assert.deepEqual(run('--mode', 'survival', '--goal', 'survival_scout').modes, {
            ...survival.modes,
            hunting: false,
            aggression: false,
            self_defense: false,
            cowardice: true,
        });
        assert.equal(run('--mode', 'survival', '--goal', 'survival_scout', '--no-init-message').modes, undefined);
        assert.equal(run().modes, undefined);
    } finally {
        rmSync(fixture, { recursive: true, force: true });
    }
});
