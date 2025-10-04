walker play_rps_game {
    has user_choice;
    has ai_choice;
    has result;
    has llm_response;

    can run {
        # Step 1: Get user input (hardcoded for demo)
        user_choice = "rock";  # You can pass this as an argument too

        # Step 2: Randomly select AI's move
        options = ["rock", "paper", "scissors"];
        ai_choice = options[randint(0, 2)];

        # Step 3: Determine result
        if user_choice == ai_choice {
            result = "It's a tie!";
        } elif (user_choice == "rock" and ai_choice == "scissors") or
              (user_choice == "paper" and ai_choice == "rock") or
              (user_choice == "scissors" and ai_choice == "paper") {
            result = "You win!";
        } else {
            result = "AI wins!";
        }

        report "You chose: " + user_choice;
        report "AI chose: " + ai_choice;
        report result;

        # Step 4: Call LLM for smart commentary
        http.post "https://api.openai.com/v1/chat/completions" {
            headers = {
                "Content-Type": "application/json",
                "Authorization": "Bearer sk-XXXXXX"  # Replace with your API key
            };
            body = {
                "model": "gpt-3.5-turbo",
                "messages": [
                    {
                        "role": "user",
                        "content": "In a game of Rock Paper Scissors, I chose " + user_choice +
                                   ", the AI chose " + ai_choice + ". " + result +
                                   " Please comment on this round in a fun way."
                    }
                ]
            };
        } into llm_response;

        if llm_response.status == 200 {
            comment = llm_response.body["choices"][0]["message"]["content"];
            report "AI says: " + comment;
        } else {
            report "LLM call failed!";
        }
    }
}

