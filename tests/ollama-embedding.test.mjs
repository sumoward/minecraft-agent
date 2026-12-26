import assert from 'node:assert/strict';
import { test } from 'node:test';
import { Ollama } from '../vendor/mindcraft/src/models/ollama.js';
import { Examples } from '../vendor/mindcraft/src/utils/examples.js';

test('Ollama requests embeddings with the prompt field expected by the legacy endpoint', async () => {
    const ollama = new Ollama('embeddinggemma');
    ollama.send = async (endpoint, body) => {
        assert.equal(endpoint, '/api/embeddings');
        assert.deepEqual(body, { model: 'embeddinggemma', prompt: 'grass blocks' });
        return { embedding: [0.1, 0.2] };
    };
    assert.deepEqual(await ollama.embed('grass blocks'), [0.1, 0.2]);
});

test('Ollama rejects empty or missing vectors rather than using them for example selection', async () => {
    const ollama = new Ollama('embeddinggemma');
    for (const response of [{ embedding: [] }, null]) {
        ollama.send = async () => response;
        await assert.rejects(ollama.embed('grass blocks'), /did not return an embedding vector/);
    }

    const examples = new Examples(ollama, 1);
    const grass = [{ role: 'user', content: 'grass blocks' }];
    const stone = [{ role: 'user', content: 'stone bricks' }];
    ollama.send = async () => ({ embedding: [] });
    await examples.load([stone, grass]);
    assert.equal(examples.model, null);
    assert.deepEqual(await examples.getRelevant(grass), [grass]);
});
