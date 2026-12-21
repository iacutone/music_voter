defmodule MusicVoterWeb.MusicVoterViewTest do
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  alias MusicVoter.{Song, User}
  alias MusicVoterWeb.MusicVoterView

  @alice User.new("Alice", "alice")
  @bob User.new("Bob", "bob")

  defp controls(assigns), do: render_component(&MusicVoterView.controls/1, assigns)

  describe "controls/1" do
    test "while playing shows previous, stop and next for the current song" do
      song = Song.new(%{vid: "abc", title: "T"}, @alice)
      out = controls(now_playing: song, can_play: true, has_previous: true)

      assert out =~ ~s(phx-click="previous")
      assert out =~ ~s(phx-click="stop")
      assert out =~ ~s(phx-click="next")
      assert out =~ ~s(phx-value-id="#{song.id}")
      refute out =~ ~s(phx-click="play")
    end

    test "when stopped shows play and no next" do
      out = controls(now_playing: nil, can_play: true, has_previous: false)

      assert out =~ ~s(phx-click="play")
      refute out =~ ~s(phx-click="next")
    end

    test "disables play when there's nothing to play" do
      out = controls(now_playing: nil, can_play: false, has_previous: false)
      assert out =~ ~r/phx-click="play"[^>]*disabled/
    end
  end

  describe "vote_button/1" do
    test "shows whether the user has voted and is labelled for screen readers" do
      song = Song.new(%{vid: "abc", title: "Tune"}, @alice)

      voted = render_component(&MusicVoterView.vote_button/1, song: song, user: @alice)
      assert voted =~ ~s(aria-pressed="true")
      assert voted =~ "Remove your vote for Tune"

      not_voted = render_component(&MusicVoterView.vote_button/1, song: song, user: @bob)
      assert not_voted =~ ~s(aria-pressed="false")
      assert not_voted =~ "Vote for Tune"
    end
  end

  test "labels" do
    assert MusicVoterView.votes_label(1) == "1 vote"
    assert MusicVoterView.votes_label(3) == "3 votes"
    assert MusicVoterView.comment_label([]) == "Comment"
    assert MusicVoterView.listening_label(["a", "b"]) == "2 listening"

    song = Song.new(%{vid: "abc", title: "T"}, @bob)
    assert MusicVoterView.voters_title(song) == "Voted by Bob"
  end
end
