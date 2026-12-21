defmodule MusicVoterWeb.SessionController do
  use MusicVoterWeb, :controller

  # A long-lived signed cookie that remembers who you are, so signing in
  # again (or changing your name) keeps your votes instead of creating a new
  # person who can vote a second time.
  @uid_cookie "music_voter_uid"
  @uid_max_age 60 * 60 * 24 * 365

  def new(conn, _) do
    current = get_session(conn, :current_user)
    render(conn, "new.html", conn: conn, name: current && current.name)
  end

  def create(conn, %{"user" => %{"name" => name}}) do
    case String.trim(name) do
      "" ->
        conn
        |> put_flash(:error, "Please enter a name.")
        |> redirect(to: Routes.session_path(conn, :new))

      name ->
        conn = fetch_cookies(conn, signed: [@uid_cookie])
        user = MusicVoter.User.new(name, conn.cookies[@uid_cookie])

        conn
        |> put_resp_cookie(@uid_cookie, user.id, sign: true, max_age: @uid_max_age)
        |> put_session(:current_user, user)
        |> redirect(to: Routes.page_path(conn, :index))
    end
  end

  def delete(conn, _) do
    conn
    |> configure_session(drop: true)
    |> redirect(to: Routes.session_path(conn, :new))
  end
end
