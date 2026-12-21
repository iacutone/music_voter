defmodule MusicVoterWeb.SessionControllerTest do
  use MusicVoterWeb.ConnCase

  defp sign_in(conn, name), do: post(conn, "/sessions", %{"user" => %{"name" => name}})

  test "GET /sessions/new shows the sign-in form", %{conn: conn} do
    html = conn |> get("/sessions/new") |> html_response(200)
    assert html =~ "Your name"
    assert html =~ "Join the room"
  end

  test "signing in stores the user and redirects to the room", %{conn: conn} do
    conn = sign_in(conn, "  Alice ")

    assert redirected_to(conn) == "/"
    assert %MusicVoter.User{name: "Alice"} = get_session(conn, :current_user)
  end

  test "a blank name is rejected", %{conn: conn} do
    conn = sign_in(conn, "   ")

    assert redirected_to(conn) == "/sessions/new"
    refute get_session(conn, :current_user)
  end

  test "signing in again (e.g. changing your name) keeps the same user id", %{conn: conn} do
    first = sign_in(conn, "Alice")
    id = get_session(first, :current_user).id

    second = first |> recycle() |> sign_in("Ally")
    assert %MusicVoter.User{name: "Ally", id: ^id} = get_session(second, :current_user)
  end

  test "signing out clears the session but keeps the identity cookie", %{conn: conn} do
    conn = sign_in(conn, "Alice")
    id = get_session(conn, :current_user).id

    conn = conn |> recycle() |> delete("/sessions")
    assert redirected_to(conn) == "/sessions/new"

    conn = conn |> recycle() |> get("/")
    assert redirected_to(conn) == "/sessions/new"

    conn = conn |> recycle() |> sign_in("Alice")
    assert get_session(conn, :current_user).id == id
  end

  test "the change-name form is prefilled", %{conn: conn} do
    conn = sign_in(conn, "Alice")
    html = conn |> recycle() |> get("/sessions/new") |> html_response(200)

    assert html =~ ~s(value="Alice")
    assert html =~ "Save name"
  end
end
