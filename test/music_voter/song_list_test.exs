defmodule MusicVoter.SongListTest do
  use ExUnit.Case, async: false

  alias MusicVoter.{Comment, Queue, SongList, User}

  @moduletag :tmp_dir

  @alice User.new("Alice", "alice")
  @bob User.new("Bob", "bob")

  defp start(path) do
    start_supervised!({SongList, name: nil, path: path}, id: make_ref(), restart: :temporary)
  end

  test "broadcasts the new queue to subscribers after a change" do
    server = start(nil)
    SongList.subscribe()

    assert :added = SongList.add_song(server, %{vid: "a", title: "A"}, @alice)
    assert_receive {SongList, %Queue{} = queue}
    assert [%{vid: "a"}] = Queue.upcoming(queue)

    :ok = SongList.play(server)
    assert_receive {SongList, %Queue{now_playing: id}} when not is_nil(id)
  end

  test "doesn't broadcast when nothing changed" do
    server = start(nil)
    SongList.subscribe()
    :ok = SongList.previous(server)
    refute_receive {SongList, _}
  end

  test "the whole room survives a restart", %{tmp_dir: dir} do
    path = Path.join(dir, "songs.dets")
    server = start(path)

    :added = SongList.add_song(server, %{vid: "a", title: "A"}, @alice)
    :added = SongList.add_song(server, %{vid: "b", title: "B"}, @alice)
    :added = SongList.add_song(server, %{vid: "c", title: "C"}, @alice)
    a = Queue.find_by_vid(SongList.queue(server), "a").id
    c = Queue.find_by_vid(SongList.queue(server), "c").id

    :ok = SongList.toggle_vote(server, c, @bob)
    :ok = SongList.add_comment(server, c, Comment.new("Bob", "nice"))
    :ok = SongList.play(server)
    :ok = SongList.next(server, c)
    before = SongList.queue(server)

    :ok = GenServer.stop(server)

    restarted = start(path)
    after_restart = SongList.queue(restarted)
    assert after_restart == before
    assert Queue.now_playing(after_restart).id == a
    assert [%{vid: "c", comments: [%{text: "nice"}]}] = Queue.played(after_restart)

    # New songs don't reuse ids of saved songs.
    :added = SongList.add_song(restarted, %{vid: "d", title: "D"}, @alice)
    ids = Enum.map(SongList.queue(restarted).songs, & &1.id)
    assert ids == Enum.uniq(ids)
  end
end
