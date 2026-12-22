defmodule MusicVoter.YouTube do
  @moduledoc """
  Searches YouTube for videos.

  Returns `{:ok, results}` where each result is a map with `:vid`, `:title`,
  `:channel` and `:thumbnail`, or `{:error, :quota}` / `{:error, :unavailable}`
  so the UI can tell people why they got nothing back.
  """
  require Logger

  @search_url "https://www.googleapis.com/youtube/v3/search"

  def search(query) do
    key = System.get_env("YOUTUBE_API_KEY")
    url = "#{@search_url}?part=snippet&maxResults=5&q=#{URI.encode(query)}&type=video&key=#{key}"

    case MusicVoter.HTTPClient.get!(url) do
      %{status_code: 200, body: body} ->
        {:ok, body |> Poison.decode!() |> Map.get("items", []) |> Enum.flat_map(&to_result/1)}

      %{status_code: 403} = error ->
        Logger.error("API quota reached #{inspect(error)}")
        {:error, :quota}

      error ->
        Logger.error("YouTube search failed #{inspect(error)}")
        {:error, :unavailable}
    end
  rescue
    error ->
      Logger.error("YouTube search failed #{Exception.format(:error, error)}")
      {:error, :unavailable}
  end

  # Returns a one-item list for a playable video, or [] for anything else, so
  # one odd item (no videoId, no snippet) can't throw away the whole search.
  defp to_result(%{"id" => %{"videoId" => vid}} = item) when is_binary(vid) do
    snippet = if is_map(item["snippet"]), do: item["snippet"], else: %{}

    [
      %{
        vid: vid,
        title: decode(snippet["title"]) || "Untitled video",
        channel: decode(snippet["channelTitle"]),
        thumbnail: get_in(snippet, ["thumbnails", "default", "url"])
      }
    ]
  end

  defp to_result(item) do
    Logger.warning("Skipping YouTube search item without a video id: #{inspect(shape(item))}")
    []
  end

  # Just enough of an item to diagnose it, without logging the whole response.
  defp shape(%{} = item), do: %{kind: item["kind"], id: item["id"], keys: Map.keys(item)}
  defp shape(item), do: item

  defp decode(nil), do: nil
  defp decode(text), do: HtmlEntities.decode(text)
end
