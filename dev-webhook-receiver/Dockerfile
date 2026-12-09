FROM ruby:3.4.13-slim

WORKDIR /app

COPY Gemfile Gemfile.lock ./
RUN bundle install

COPY receiver.rb signature_verification.rb response_scenario.rb ./

EXPOSE 4567

CMD ["ruby", "receiver.rb"]
