/// A small output layer on the frozen encoder: a linear layer on one word, corrected by a hidden layer that
/// also reads the words beside it. Both read a constant after the words in place of a bias.
struct ResidualHead {
    let base, up, down: LinearWeight

    var matrices: [LinearWeight] { [base, up, down] }
}
