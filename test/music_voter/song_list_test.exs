defmodule MusicVoter.SongListTest do
  use ExUnit.Case, async: true

  alias MusicVoter.{Comment, Song, SongList}

  @moduletag :tmp_dir

  @socket %{assigns: %{user: %{id: 42, name: "Alice"}}}

  defp start(path) do
    start_supervised!({SongList, name: nil, path: path}, id: make_ref(), restart: :temporary)
  end

  test "songs survive a restart", %{tmp_dir: dir} do
    path = Path.join(dir, "songs.dets")
    server = start(path)

    SongList.add_song(server, Song.new("vid1", "One"), @socket)
    SongList.add_song(server, Song.new("vid2", "Two"), @socket)
    [%{id: id} | _] = SongList.songs(server)
    SongList.increment_score(server, id, @socket)
    SongList.add_comment(server, id, Comment.new("Alice", "nice"), @socket)
    before = SongList.songs(server)

    :ok = GenServer.stop(server)

    restarted = start(path)
    assert SongList.songs(restarted) == before
    assert [%{score: 2, votes: [42], comments: [%{text: "nice"}]} | _] = SongList.songs(restarted)
  end

  test "keeps songs in memory only when no path is given" do
    server = start(nil)
    SongList.add_song(server, Song.new("vid1", "One"), @socket)
    assert [%{vid: "vid1"}] = SongList.songs(server)
  end
end
