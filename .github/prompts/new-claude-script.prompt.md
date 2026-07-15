---
description: "Create a new Python script that uses the Anthropic Claude API with proper environment configuration"
---
# New Claude Script

Create a new Python script with the following structure:

1. Import required modules (`os`, `pathlib.Path`, `anthropic.Anthropic`, `dotenv.load_dotenv`)
2. Load environment variables from the `.env` file in the `python/` directory
3. Initialize the Anthropic client with `api_key`, `base_url`, and `timeout`
4. Assert all required config is present
5. Implement the requested functionality using `client.messages.create()`

## Variables

- `topic` — What should the script do? (e.g., "chatbot", "summarizer", "code reviewer")

## Requirements

- Follow PEP 8
- Use type hints
- Handle API errors gracefully
