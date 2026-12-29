"""Runs the teacher model over batches of chats."""
import copy

import mlx.core as mx
from mlx_lm import batch_generate, load
from mlx_lm.models.cache import make_prompt_cache
from mlx_lm.sample_utils import make_sampler


class Teacher:
    def __init__(self, path):
        self.model, self.tokenizer = load(path)

    def chat(self, system, user, examples=()):
        """The tokens of a chat. Each example is a user message and the answer it should get.

        A chat without a system text starts with the first message.
        """
        messages = [{"role": "system", "content": system}] if system else []
        for question, answer in examples:
            messages.append({"role": "user", "content": question})
            messages.append({"role": "assistant", "content": answer})
        return self.tokenizer.apply_chat_template(
            messages + [{"role": "user", "content": user}],
            add_generation_prompt=True,
            enable_thinking=False,
        )

    def answer(self, chats, max_tokens, batch_size, prefill_batch_size, starts=None, **sampling):
        """The teacher's answers. A chat with a SharedStart in starts is only read from its end."""
        caches = {}
        if starts:
            chats = [start.rest_of(chat) for start, chat in zip(starts, chats)]
            caches["prompt_caches"] = [copy.deepcopy(start.cache) for start in starts]
        response = batch_generate(
            self.model,
            self.tokenizer,
            chats,
            max_tokens=max_tokens,
            sampler=make_sampler(**sampling),
            completion_batch_size=batch_size,
            prefill_batch_size=prefill_batch_size,
            **caches,
        )
        return response.texts


class SharedStart:
    """The instructions that many chats begin with, read once and reused."""

    def __init__(self, teacher, chat, other_chat):
        """Finds the shared part from two chats that differ in the first word of the message."""
        shared = next(i for i, (a, b) in enumerate(zip(chat, other_chat)) if a != b)
        self.tokens = chat[: shared - 1]
        self.cache = make_prompt_cache(teacher.model)
        teacher.model(mx.array(self.tokens)[None], cache=self.cache)
        mx.eval([layer.state for layer in self.cache])

    def rest_of(self, chat):
        if chat[: len(self.tokens)] != self.tokens:
            raise ValueError("The chat does not begin with the shared instructions.")
        return chat[len(self.tokens) :]
