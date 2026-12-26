"""Runs the teacher model over batches of chats."""
from mlx_lm import batch_generate, load
from mlx_lm.sample_utils import make_sampler


class Teacher:
    def __init__(self, path):
        self.model, self.tokenizer = load(path)

    def chat(self, system, user):
        return self.tokenizer.apply_chat_template(
            [{"role": "system", "content": system}, {"role": "user", "content": user}],
            add_generation_prompt=True,
            enable_thinking=False,
        )

    def answer(self, chats, max_tokens, batch_size, prefill_batch_size, **sampling):
        response = batch_generate(
            self.model,
            self.tokenizer,
            chats,
            max_tokens=max_tokens,
            sampler=make_sampler(**sampling),
            completion_batch_size=batch_size,
            prefill_batch_size=prefill_batch_size,
        )
        return response.texts
