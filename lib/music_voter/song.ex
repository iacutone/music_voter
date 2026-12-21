defmodule MusicVoter.Song do
  @moduledoc """
  A song in the queue. `votes` maps voter id => voter name; the score is
  the number of votes, and the person who adds a song votes for it.
  """
  @type t :: %__MODULE__{}

  defstruct [:id, :title, :url, :vid, :thumbnail, :channel, :added_by, comments: [], votes: %{}]

  def new(attrs, %MusicVoter.User{} = user) do
    vid = Map.fetch!(attrs, :vid)

    %__MODULE__{
      id: System.unique_integer([:positive, :monotonic]),
      vid: vid,
      title: Map.fetch!(attrs, :title),
      url: "https://www.youtube.com/watch?v=#{vid}",
      thumbnail: Map.get(attrs, :thumbnail),
      channel: Map.get(attrs, :channel),
      added_by: user.name,
      votes: %{user.id => user.name}
    }
  end

  def score(%__MODULE__{votes: votes}), do: map_size(votes)

  def voted?(%__MODULE__{votes: votes}, %MusicVoter.User{id: id}), do: Map.has_key?(votes, id)

  def voter_names(%__MODULE__{votes: votes}), do: votes |> Map.values() |> Enum.sort()
end
