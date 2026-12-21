defmodule MusicVoter.SongStoreTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias MusicVoter.{Song, SongStore}

  @moduletag :tmp_dir

  test "saves and loads songs", %{tmp_dir: dir} do
    path = Path.join(dir, "nested/songs.dets")
    songs = [Song.new("vid1", "One"), Song.new("vid2", "Two")]

    store = SongStore.open(path)
    assert SongStore.load(store) == []
    assert :ok = SongStore.save(store, songs)
    :ok = SongStore.close(store)

    assert File.exists?(path)
    assert SongStore.load(SongStore.open(path)) == songs
  end

  test "loads songs saved with fields the Song struct no longer has", %{tmp_dir: dir} do
    path = Path.join(dir, "songs.dets")
    store = SongStore.open(path)
    {:dets, table} = store

    old = Song.new("vid1", "One") |> Map.from_struct() |> Map.put(:retired_field, true)
    :ok = :dets.insert(table, {:songs, [old]})

    assert [%Song{vid: "vid1", title: "One"} = song] = SongStore.load(store)
    refute Map.has_key?(song, :retired_field)
  end

  test "is disabled without a path" do
    assert SongStore.open(nil) == :disabled
    assert SongStore.load(:disabled) == []
    assert SongStore.save(:disabled, [Song.new("v", "t")]) == :ok
  end

  test "falls back to memory-only when the file can't be opened", %{tmp_dir: dir} do
    # A directory where the file should be makes opening fail.
    path = Path.join(dir, "songs.dets")
    File.mkdir_p!(path)

    log = capture_log(fn -> assert SongStore.open(path) == :disabled end)
    assert log =~ "Songs will not be saved"
  end
end
