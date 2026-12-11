# frozen_string_literal: true

module IGamingTools
  # An error answer from the API, or a failure to reach it or to read its answer.
  #
  # For an HTTP error answer (status 400 or above) {#status} is the HTTP status,
  # {#detail} the API's "detail" message (or field errors joined into one line),
  # {#code} its machine-readable "code" and {#field_errors} its per-field messages.
  # For a missing API key, a network failure or an answer that is not JSON,
  # {#status}, {#detail} and {#code} are nil and {#field_errors} is empty.
  class Error < StandardError
    # @return [Integer, nil] HTTP status of the error answer, nil when there is none
    attr_reader :status

    # @return [String, nil] the API's "detail" message, or field errors as "field: message; ..."
    attr_reader :detail

    # @return [String, nil] machine-readable error code, such as "not_found", when the API sends one
    attr_reader :code

    # @return [Hash{String => Array<String>}] per-field validation messages,
    #   such as {"rtp_min" => ["Enter a number."]}
    attr_reader :field_errors

    # @param message [String] the error message
    # @param status [Integer, nil] HTTP status of the answer
    # @param detail [String, nil] the API's "detail" message
    # @param code [String, nil] the API's "code"
    # @param field_errors [Hash{String => Array<String>}] the API's "field_errors"
    def initialize(message = nil, status: nil, detail: nil, code: nil, field_errors: {})
      super(message)
      @status = status
      @detail = detail
      @code = code
      @field_errors = field_errors.freeze
    end
  end

  # The API could not be reached, or its answer could not be read.
  #
  # A custom transport raises this for network failures; the client re-raises it
  # with a message that names the API.
  class TransportError < Error
  end
end
