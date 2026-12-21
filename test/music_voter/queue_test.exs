defmodule MusicVoter.QueueTest do
  use ExUnit.Case, async: true

  alias MusicVoter.{Comment, Queue, Song, User}

  @alice User.new("Alice", "alice")
  @bob User.new("Bob", "bob")
  @cara User.new("Cara", "cara")

  defp song(vid), do: %{vid: vid, title: "Song #{vid}"}

  defp add(q, vid, user \\ @alice) do
    {_, q} = Queue.add(q, song(vid), user)
    q
  end

  defp id(q, vid), do: Queue.find_by_vid(q, vid).id
  defp vids(songs), do: Enum.map(songs, & &1.vid)

  describe "add/3" do
    test "adds a song with the adder's vote" do
      {:added, q} = Queue.add(Queue.new(), song("a"), @alice)
      [s] = Queue.upcoming(q)

      assert s.added_by == "Alice"
      assert Song.score(s) == 1
      assert Song.voted?(s, @alice)
      assert s.url == "https://www.youtube.com/watch?v=a"
    end

    test "gives every song a unique id" do
      q = Queue.new() |> add("a") |> add("b") |> add("c")
      assert q.songs |> Enum.map(& &1.id) |> Enum.uniq() |> length() == 3
    end

    test "adding a song that is already queued counts a vote instead of duplicating it" do
      q = add(Queue.new(), "a", @alice)

      assert {:voted, q} = Queue.add(q, song("a"), @bob)
      assert [s] = Queue.upcoming(q)
      assert Song.score(s) == 2

      assert {:already_queued, ^q} = Queue.add(q, song("a"), @bob)
    end

    test "adding a played song puts it back in the queue" do
      q = add(Queue.new(), "a") |> Queue.play()
      q = Queue.next(q, id(q, "a"))
      assert vids(Queue.played(q)) == ["a"]

      {:already_queued, q} = Queue.add(q, song("a"), @alice)
      assert vids(Queue.upcoming(q)) == ["a"]
      assert Queue.played(q) == []
    end
  end

  describe "toggle_vote/3" do
    test "adds then removes a vote" do
      q = add(Queue.new(), "a", @alice)
      a = id(q, "a")

      q = Queue.toggle_vote(q, a, @bob)
      assert Song.score(Queue.find(q, a)) == 2
      assert Song.voter_names(Queue.find(q, a)) == ["Alice", "Bob"]

      q = Queue.toggle_vote(q, a, @bob)
      assert Song.score(Queue.find(q, a)) == 1
    end
  end

  test "upcoming is sorted by score, then by the order songs were added" do
    q = Queue.new() |> add("a") |> add("b") |> add("c")
    assert vids(Queue.upcoming(q)) == ["a", "b", "c"]

    q = Queue.toggle_vote(q, id(q, "c"), @bob)
    assert vids(Queue.upcoming(q)) == ["c", "a", "b"]
  end

  test "add_comment/3 keeps comments in the order they were posted" do
    q = add(Queue.new(), "a")
    a = id(q, "a")

    q =
      q
      |> Queue.add_comment(a, Comment.new("Alice", "first"))
      |> Queue.add_comment(a, Comment.new("Bob", "second"))

    assert Enum.map(Queue.find(q, a).comments, & &1.text) == ["first", "second"]
  end

  describe "playback" do
    setup do
      q = Queue.new() |> add("a") |> add("b") |> add("c")
      %{q: q}
    end

    test "play starts the top-voted song", %{q: q} do
      q = Queue.toggle_vote(q, id(q, "b"), @bob)
      assert Queue.play(q) |> Queue.now_playing() |> Map.get(:vid) == "b"
    end

    test "play does nothing with an empty queue" do
      assert Queue.play(Queue.new()).now_playing == nil
    end

    test "the playing song is pinned: votes don't change it or the order of what played",
         %{q: q} do
      q = Queue.play(q)
      assert Queue.now_playing(q).vid == "a"
      assert vids(Queue.upcoming(q)) == ["b", "c"]

      # Others vote while "a" plays: "c" jumps ahead of "b", "a" keeps playing.
      q = q |> Queue.toggle_vote(id(q, "c"), @bob) |> Queue.toggle_vote(id(q, "c"), @cara)
      assert Queue.now_playing(q).vid == "a"
      assert vids(Queue.upcoming(q)) == ["c", "b"]

      q = Queue.next(q, id(q, "a"))
      assert Queue.now_playing(q).vid == "c"
      assert vids(Queue.played(q)) == ["a"]
      assert vids(Queue.upcoming(q)) == ["b"]
    end

    test "next only advances from the song that is actually playing", %{q: q} do
      q = Queue.play(q)
      a = id(q, "a")
      q = Queue.next(q, a)
      assert Queue.now_playing(q).vid == "b"

      # A second "ended" report for song a is ignored instead of skipping b.
      assert Queue.next(q, a) == q
    end

    test "next after the last song stops playback", %{q: q} do
      q = Queue.play(q)
      q = Queue.next(q, id(q, "a"))
      q = Queue.next(q, id(q, "b"))
      q = Queue.next(q, id(q, "c"))

      assert Queue.now_playing(q) == nil
      assert vids(Queue.played(q)) == ["c", "b", "a"]
    end

    test "previous returns to the last played song and requeues the current one", %{q: q} do
      q = Queue.play(q)
      q = Queue.next(q, id(q, "a"))
      q = Queue.previous(q)

      assert Queue.now_playing(q).vid == "a"
      assert Queue.played(q) == []
      assert vids(Queue.upcoming(q)) == ["b", "c"]
    end

    test "previous with no history does nothing", %{q: q} do
      q = Queue.play(q)
      assert Queue.previous(q) == q
    end

    test "stop keeps the song in the queue", %{q: q} do
      q = q |> Queue.play() |> Queue.stop()
      assert Queue.now_playing(q) == nil
      assert vids(Queue.upcoming(q)) == ["a", "b", "c"]
    end

    test "requeue moves a played song back to upcoming", %{q: q} do
      q = Queue.play(q)
      q = Queue.next(q, id(q, "a"))
      q = Queue.requeue(q, id(q, "a"))

      assert Queue.played(q) == []
      assert "a" in vids(Queue.upcoming(q))
    end
  end
end
