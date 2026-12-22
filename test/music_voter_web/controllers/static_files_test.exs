defmodule MusicVoterWeb.StaticFilesTest do
  use MusicVoterWeb.ConnCase, async: true

  # These live in priv/static so Plug.Static serves them; esbuild only builds
  # priv/static/assets, so anything left under assets/static would 404.
  for path <- ["/favicon.ico", "/robots.txt", "/images/phoenix.png"] do
    test "serves #{path}", %{conn: conn} do
      assert conn |> get(unquote(path)) |> response(200)
    end
  end
end
