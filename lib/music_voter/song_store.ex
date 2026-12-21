defmodule MusicVoter.SongStore do
  @moduledoc """
  Saves the room's queue (songs, votes, comments, what is playing and
  what has played) to a DETS file so it survives restarts and deploys.

  On Fly the file must live on a mounted volume (see `DATA_DIR` in
  `fly.toml`); anything written elsewhere is wiped on every deploy.

  When no path is configured, or the file can't be opened, the store is
  `:disabled` and the app keeps working in memory only.
  """
  require Logger

  alias MusicVoter.{Queue, Song}

  @type t :: {:dets, term()} | :disabled

  @spec open(String.t() | nil) :: t()
  def open(nil), do: :disabled

  def open(path) do
    with :ok <- File.mkdir_p(Path.dirname(path)),
         {:ok, table} <-
           :dets.open_file({__MODULE__, path}, file: String.to_charlist(path), type: :set) do
      {:dets, table}
    else
      {:error, reason} ->
        Logger.error(
          "Could not open song store at #{path}: #{inspect(reason)}. Songs will not be saved."
        )

        :disabled
    end
  end

  @doc "Returns the saved queue, or an empty one if nothing was saved."
  @spec load(t()) :: Queue.t()
  def load(:disabled), do: Queue.new()

  def load({:dets, table}) do
    case :dets.lookup(table, :queue) do
      [{:queue, saved}] -> from_saved(saved)
      [] -> Queue.new()
    end
  end

  @doc "Saves the queue and flushes it to disk."
  @spec save(t(), Queue.t()) :: :ok
  def save(:disabled, _queue), do: :ok

  def save({:dets, table}, %Queue{} = queue) do
    with :ok <- :dets.insert(table, {:queue, to_saved(queue)}),
         :ok <- :dets.sync(table) do
      :ok
    else
      {:error, reason} ->
        Logger.error("Could not save songs: #{inspect(reason)}")
        :ok
    end
  end

  @spec close(t()) :: :ok
  def close(:disabled), do: :ok
  def close({:dets, table}), do: :dets.close(table)

  # Stored as plain maps, not structs, so adding or removing fields on Queue
  # or Song later doesn't break loading a file saved by an older version.
  defp to_saved(%Queue{} = queue) do
    queue
    |> Map.from_struct()
    |> Map.update!(:songs, fn songs -> Enum.map(songs, &Map.from_struct/1) end)
  end

  defp from_saved(saved) do
    songs = saved |> Map.get(:songs, []) |> Enum.map(&struct(Song, &1))
    struct(Queue, Map.put(saved, :songs, songs))
  end
end
