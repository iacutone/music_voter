import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :music_voter, MusicVoterWeb.Endpoint,
  http: [port: 4002],
  secret_key_base:
    "test-only-secret-key-base-test-only-secret-key-base-test-only-secret-key-base-0000",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Never hit the real YouTube API in tests; use the Mox mock.
config :music_voter, :http_client, MusicVoter.HTTPClientMock

# Tests keep songs in memory unless a test passes its own :path.
config :music_voter, :song_store_path, nil
