defmodule MusicVoterWeb.MusicVoterLiveTest do
  # Uses the app-wide SongList, so it can't run alongside other tests.
  use MusicVoterWeb.ConnCase, async: false

  import Mox
  import Phoenix.LiveViewTest

  alias MusicVoter.{Queue, SongList, User}

  setup :set_mox_global
  setup :verify_on_exit!

  setup do
    :sys.replace_state(SongList, &%{&1 | queue: Queue.new()})
    on_exit(fn -> :sys.replace_state(SongList, &%{&1 | queue: Queue.new()}) end)
    :ok
  end

  defp join(name, id) do
    user = User.new(name, id)

    {:ok, view, _html} =
      live_isolated(build_conn(), MusicVoterWeb.MusicVoterLive, session: %{"user" => user})

    view
  end

  defp youtube_returns(results) do
    items =
      Enum.map(results, fn {vid, title} ->
        %{"id" => %{"videoId" => vid}, "snippet" => %{"title" => title, "channelTitle" => "Chan"}}
      end)

    expect(MusicVoter.HTTPClientMock, :get!, fn _ ->
      %{status_code: 200, body: Jason.encode!(%{"items" => items})}
    end)
  end

  defp search_and_add(view, vid, title) do
    youtube_returns([{vid, title}])
    view |> form("#search-form", search: %{query: title}) |> render_submit()
    view |> element(~s(button[phx-value-vid="#{vid}"])) |> render_click()
  end

  defp song_id(vid), do: Queue.find_by_vid(SongList.queue(), vid).id

  test "shows an empty state and who is listening" do
    view = join("Alice", "alice")
    html = render(view)

    assert html =~ "The queue is empty"
    assert html =~ "1 listening"
    assert html =~ "Alice"
  end

  test "searching shows results with channel, and adding clears the results" do
    view = join("Alice", "alice")
    youtube_returns([{"v1", "First Song"}])

    html = view |> form("#search-form", search: %{query: "first"}) |> render_submit()
    assert html =~ "First Song"
    assert html =~ "Chan"

    html = view |> element(~s(button[phx-value-vid="v1"])) |> render_click()
    assert html =~ "Added “First Song”."
    refute html =~ "Results"
    assert render(view) =~ "Added by Alice"
    assert_push_event(view, "reset-form", %{id: "search-form"})
  end

  test "search results mark songs already in the queue" do
    view = join("Alice", "alice")
    search_and_add(view, "v1", "First Song")

    youtube_returns([{"v1", "First Song"}])
    html = view |> form("#search-form", search: %{query: "first"}) |> render_submit()
    assert html =~ "In queue ✓"
  end

  test "explains when search is unavailable or finds nothing" do
    view = join("Alice", "alice")

    expect(MusicVoter.HTTPClientMock, :get!, fn _ -> %{status_code: 403, body: "{}"} end)

    html =
      ExUnit.CaptureLog.with_log(fn ->
        view |> form("#search-form", search: %{query: "x"}) |> render_submit()
      end)
      |> elem(0)

    assert html =~ "quota has been used up"

    youtube_returns([])
    html = view |> form("#search-form", search: %{query: "nothing"}) |> render_submit()
    assert html =~ "No videos found"
  end

  test "votes can be toggled and other listeners see them live" do
    alice = join("Alice", "alice")
    bob = join("Bob", "bob")
    search_and_add(alice, "v1", "First Song")
    id = song_id("v1")

    vote = ~s(#song-#{id} button.vote)
    assert bob |> element(vote) |> render() =~ ~s(aria-pressed="false")

    bob |> element(vote) |> render_click()
    assert render(alice) =~ "2 votes"
    assert bob |> element(vote) |> render() =~ ~s(aria-pressed="true")

    bob |> element(vote) |> render_click()
    assert render(alice) =~ "1 vote"
  end

  test "playback is shared and only advances once per song" do
    alice = join("Alice", "alice")
    bob = join("Bob", "bob")
    search_and_add(alice, "v1", "First Song")
    search_and_add(alice, "v2", "Second Song")
    first = song_id("v1")

    alice |> element("button[phx-click=play]") |> render_click()
    assert bob |> element("#player") |> render() =~ ~s(data-vid="v1")

    # Both players report the end of the first song; the room advances once.
    render_hook(alice, "song_ended", %{"id" => to_string(first)})
    render_hook(bob, "song_ended", %{"id" => to_string(first)})

    assert bob |> element("#player") |> render() =~ ~s(data-vid="v2")
    assert render(bob) =~ "Played (1)"

    bob |> element("button[phx-click=previous]") |> render_click()
    assert alice |> element("#player") |> render() =~ ~s(data-vid="v1")
  end

  test "comments are collapsed until opened and the form resets after posting" do
    view = join("Alice", "alice")
    search_and_add(view, "v1", "First Song")
    id = song_id("v1")

    refute has_element?(view, "#comment-form-#{id}")
    view |> element("#song-#{id} .comments-toggle") |> render_click()

    view |> form("#comment-form-#{id}", text: "great tune") |> render_submit()
    assert_push_event(view, "reset-form", %{id: "comment-form-" <> _})
    assert render(view) =~ "great tune"
    assert view |> element("#song-#{id} .comments-toggle") |> render() =~ "1 comment"
  end

  test "presence counts a person once across tabs" do
    _tab1 = join("Alice", "alice")
    tab2 = join("Alice", "alice")
    _bob = join("Bob", "bob")

    assert render(tab2) =~ "2 listening"
  end
end
