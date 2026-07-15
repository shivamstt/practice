---
description: "Use when writing or editing Python files. Covers Python coding standards, Anthropic SDK usage, and environment configuration patterns."
applyTo: "**/*.py"
---
# Python Coding Standards

## General

- Use f-strings for string formatting
- Use `pathlib.Path` for file paths
- Add type hints to function parameters and return values
- Keep functions small and focused

## Anthropic SDK Usage

- Always initialize the client with explicit parameters:
  ```python
  client = Anthropic(
      api_key=api_key,
      base_url=base_url,
      timeout=60.0,
  )
  ```
- Validate all required environment variables with assertions before use
- Use `load_dotenv()` with explicit path when needed

## Environment Variables

- Load from `.env` using `python-dotenv`
- Required variables: `ANTHROPIC_AUTH_TOKEN`, `ANTHROPIC_BASE_URL`, `ANTHROPIC_DEFAULT_SONNET_MODEL`
- Always provide empty string defaults with `os.getenv("KEY", "")`

## Error Handling

- Use assertions for configuration validation
- Use try/except for API calls and I/O operations
- Provide meaningful error messages
