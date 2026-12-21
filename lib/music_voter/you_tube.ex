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
        {:ok, body |> Poison.decode!() |> Map.get("items", []) |> Enum.map(&to_result/1)}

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

  defp to_result(%{"id" => %{"videoId" => vid}, "snippet" => snippet}) do
    %{
      vid: vid,
      title: decode(snippet["title"]),
      channel: decode(snippet["channelTitle"]),
      thumbnail: get_in(snippet, ["thumbnails", "default", "url"])
    }
  end

  defp decode(nil), do: nil
  defp decode(text), do: HtmlEntities.decode(text)
end
