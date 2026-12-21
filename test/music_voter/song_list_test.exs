defmodule MusicVoter.SongListTest do
  use ExUnit.Case, async: false

  alias MusicVoter.{Queue, SongList, User}

  setup do
    server = start_supervised!({SongList, name: nil}, id: make_ref())
    %{server: server}
  end

  test "broadcasts the new queue to subscribers after a change", %{server: server} do
    SongList.subscribe()
    user = User.new("Alice", "alice")

    assert :added = SongList.add_song(server, %{vid: "a", title: "A"}, user)
    assert_receive {SongList, %Queue{} = queue}
    assert [%{vid: "a"}] = Queue.upcoming(queue)

    :ok = SongList.play(server)
    assert_receive {SongList, %Queue{now_playing: id}} when not is_nil(id)
  end

  test "doesn't broadcast when nothing changed", %{server: server} do
    SongList.subscribe()
    :ok = SongList.previous(server)
    refute_receive {SongList, _}
  end
end
