defmodule MusicVoter.SongStoreTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias MusicVoter.{Queue, Song, SongStore, User}

  @moduletag :tmp_dir

  @alice User.new("Alice", "alice")

  defp queue_with_songs do
    {:added, q} = Queue.add(Queue.new(), %{vid: "v1", title: "One"}, @alice)
    {:added, q} = Queue.add(q, %{vid: "v2", title: "Two"}, @alice)
    Queue.play(q)
  end

  test "saves and loads the queue", %{tmp_dir: dir} do
    path = Path.join(dir, "nested/songs.dets")
    queue = queue_with_songs()

    store = SongStore.open(path)
    assert SongStore.load(store) == Queue.new()
    assert :ok = SongStore.save(store, queue)
    :ok = SongStore.close(store)

    assert File.exists?(path)
    assert SongStore.load(SongStore.open(path)) == queue
  end

  test "loads files saved with fields the structs no longer have", %{tmp_dir: dir} do
    store = SongStore.open(Path.join(dir, "songs.dets"))
    {:dets, table} = store

    song =
      Song.new(%{vid: "v1", title: "One"}, @alice)
      |> Map.from_struct()
      |> Map.put(:retired_field, true)

    :ok = :dets.insert(table, {:queue, %{songs: [song], now_playing: nil, old_field: 1}})

    assert %Queue{songs: [%Song{vid: "v1"} = loaded], now_playing: nil, history: []} =
             SongStore.load(store)

    refute Map.has_key?(loaded, :retired_field)
  end

  test "is disabled without a path" do
    assert SongStore.open(nil) == :disabled
    assert SongStore.load(:disabled) == Queue.new()
    assert SongStore.save(:disabled, queue_with_songs()) == :ok
  end

  test "falls back to memory-only when the file can't be opened", %{tmp_dir: dir} do
    # A directory where the file should be makes opening fail.
    path = Path.join(dir, "songs.dets")
    File.mkdir_p!(path)

    log = capture_log(fn -> assert SongStore.open(path) == :disabled end)
    assert log =~ "Songs will not be saved"
  end
end
