defmodule MusicVoter.SongStore do
  @moduledoc """
  Saves the song list to a DETS file so it survives restarts and deploys.

  On Fly the file must live on a mounted volume (see `DATA_DIR` in
  `fly.toml`); anything written elsewhere is wiped on every deploy.

  When no path is configured, or the file can't be opened, the store is
  `:disabled` and the app keeps working in memory only.
  """
  require Logger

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

  @doc "Returns the saved songs, or [] if there are none."
  @spec load(t()) :: [MusicVoter.Song.t()]
  def load(:disabled), do: []

  def load({:dets, table}) do
    case :dets.lookup(table, :songs) do
      # Stored as plain maps so adding or removing Song fields later doesn't
      # break loading songs saved by an older version.
      [{:songs, songs}] -> Enum.map(songs, &struct(MusicVoter.Song, &1))
      [] -> []
    end
  end

  @doc "Saves the songs and flushes them to disk."
  @spec save(t(), [MusicVoter.Song.t()]) :: :ok
  def save(:disabled, _songs), do: :ok

  def save({:dets, table}, songs) do
    with :ok <- :dets.insert(table, {:songs, Enum.map(songs, &Map.from_struct/1)}),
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
end
