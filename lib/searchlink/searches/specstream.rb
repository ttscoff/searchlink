# frozen_string_literal: true

module SL
  # SpecStream web search
  class SpecStreamSearch
    class << self
      # Returns the settings hash for the SpecStreamSearch plugin.
      #
      # @return [Hash] settings including trigger, searches, and config entries
      #
      def settings
        {
          trigger: "ss",
          searches: [
            ["ss", "SpecStream Search"]
          ],
          config: [
            {
              key: "specstream_api_key",
              value: "xxxxxx",
              required: false,
              description: "SpecStream API key for web search (see https://specstream.ai/workspace)"
            }
          ]
        }
      end

      # Returns true if a usable SpecStream API key is configured.
      #
      # @return [Boolean] true when a non-placeholder API key is present
      #
      def api_key?
        return false unless SL.config.key?("specstream_api_key") && SL.config["specstream_api_key"]

        key = SL.config["specstream_api_key"].to_s.strip
        return false if key.empty? || key =~ /^(x{4,})?$/i

        @api_key = key

        true
      end

      # Perform a SpecStream web search and return the first result.
      #
      # @param _search_type [String] the search shortcut ("ss")
      # @param search_terms [String] the terms to search for
      # @param link_text [String] the text to display for the link
      #
      # @return [Array] [url, title, link_text] or DuckDuckGo fallback
      #
      def search(_search_type, search_terms, link_text)
        unless api_key?
          SL.notify("SpecStream not configured", "Missing SpecStream API key, defaulting to DuckDuckGo")
          return SL.ddg(search_terms, link_text, google: false)
        end

        query = ERB::Util.url_encode(search_terms.gsub("%22", '"'))
        url = "https://api.specstream.ai/v1/web-search?q=#{query}&num=1&speed=fast"

        headers = {
          "Authorization" => "Bearer #{@api_key}"
        }

        res = Curl::Json.new(url, headers: headers, symbolize_names: true)
        return SL.ddg(search_terms, link_text, google: false) unless res && res.code.to_i == 200 && res.json

        data = res.json[:data]
        sources = data.is_a?(Hash) ? data[:sources] : nil
        first = sources.is_a?(Array) ? sources.find { |r| r.is_a?(Hash) && r[:url] } : nil
        return SL.ddg(search_terms, link_text, google: false) unless first

        output_url = first[:url]
        output_title = first[:title] || link_text

        if defined?(SL.config) && SL.config.respond_to?(:[]) && output_title && SL.config["remove_seo"]
          output_title.remove_seo!(output_url)
        end

        [output_url, output_title, link_text]
      rescue StandardError => e
        SL.notify("SpecStream error", "Error fetching SpecStream results, switching to DuckDuckGo")
        SL.add_error("SpecStream error", e.message)
        SL.ddg(search_terms, link_text, google: false)
      end
    end

    SL::Searches.register "specstream", :search, self
  end
end
